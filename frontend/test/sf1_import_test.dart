import 'package:anecnotes/screens/sf1_import_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Future<PickedFile?> Function() picks(String name) => () async => (name: name, bytes: [80, 75, 3, 4]);

void main() {
  testWidgets('previews an SF1 and imports it after confirming', (tester) async {
    final server = FakeServer(role: 'admin');
    await tester.pumpWidget(server.screen(Sf1ImportScreen(pickFile: picks('sf1.xlsx'))));

    await tester.tap(find.byKey(const Key('choose-file')));
    await tester.pumpAndSettle();

    expect(find.text('Grade 8 – Sampaguita'), findsOneWidget);
    expect(find.text('1 new'), findsOneWidget);
    expect(find.text('1 already in the system'), findsOneWidget);
    expect(find.text('Row 9: LRN must be 12 digits.'), findsOneWidget);
    expect(find.text('Bautista, Kenneth Diaz'), findsOneWidget);
    expect(server.confirmedImports, isEmpty); // nothing saved yet

    final upload = server.requests.firstWhere((r) => r.url.path.endsWith('/imports/sf1'));
    expect(upload.headers['content-type'], startsWith('multipart/form-data'));
    expect(upload.body, contains('filename="sf1.xlsx"'));

    await tester.tap(find.byKey(const Key('confirm-import')));
    await tester.pumpAndSettle();

    expect(server.confirmedImports, ['imp-1']);
    expect(find.text('Imported into Grade 8 – Sampaguita'), findsOneWidget);
    expect(find.text('1 students added, 2 enrolled in the section.'), findsOneWidget);
  });

  testWidgets('shows why a file is not an SF1', (tester) async {
    final server = FakeServer(role: 'admin');
    await tester.pumpWidget(server.screen(Sf1ImportScreen(pickFile: picks('prices.xlsx'))));

    await tester.tap(find.byKey(const Key('choose-file')));
    await tester.pumpAndSettle();

    expect(find.textContaining('no "LRN" column header'), findsOneWidget);
    expect(find.byKey(const Key('confirm-import')), findsNothing);
  });

  testWidgets('asks for the section when the file does not name it', (tester) async {
    final server = FakeServer(role: 'admin');
    await tester.pumpWidget(server.screen(Sf1ImportScreen(pickFile: picks('nosection.xlsx'))));

    await tester.tap(find.byKey(const Key('choose-file')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('section-name')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('grade-level')), '9');
    await tester.enterText(find.byKey(const Key('section-name')), 'Rosal');
    await tester.tap(find.byKey(const Key('retry-preview')));
    await tester.pumpAndSettle();

    expect(find.text('Grade 8 – Rosal'), findsOneWidget);
    final retry = server.requests.lastWhere((r) => r.url.path.endsWith('/imports/sf1'));
    expect(retry.body, contains('name="grade_level"'));
  });

  testWidgets('cancelling the file picker does nothing', (tester) async {
    final server = FakeServer(role: 'admin');
    await tester.pumpWidget(server.screen(Sf1ImportScreen(pickFile: () async => null)));

    await tester.tap(find.byKey(const Key('choose-file')));
    await tester.pumpAndSettle();

    expect(server.requests, isEmpty);
  });

  testWidgets('only admins see the import menu item', (tester) async {
    await tester.pumpWidget(FakeServer(role: 'teacher').app(signedIn: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Import SF1 class list'), findsNothing);
  });

  testWidgets('an admin opens the import screen from the menu', (tester) async {
    await tester.pumpWidget(FakeServer(role: 'admin').app(signedIn: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import SF1 class list'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('choose-file')), findsOneWidget);
  });
}
