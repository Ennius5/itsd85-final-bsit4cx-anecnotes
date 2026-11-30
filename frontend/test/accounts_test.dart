import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Future<void> openAccounts(WidgetTester tester, FakeServer server) async {
  await tester.pumpWidget(server.app(signedIn: true));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('account-menu')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Manage accounts'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an admin creates an account', (tester) async {
    final server = FakeServer(role: 'admin', userId: 3);
    await openAccounts(tester, server);
    expect(find.text('Maria Santos'), findsOneWidget);

    await tester.tap(find.text('New account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('new-name')), 'Jose Reyes');
    await tester.enterText(find.byKey(const Key('new-email')), 'jose@demo.test');
    await tester.enterText(find.byKey(const Key('new-password')), 'Temp-Passw0rd-1');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(server.savedUsers.single, {
      'id': null,
      'method': 'POST',
      'name': 'Jose Reyes',
      'email': 'jose@demo.test',
      'role': 'teacher',
      'password': 'Temp-Passw0rd-1',
    });
  });

  testWidgets('an admin deactivates an account after confirming', (tester) async {
    final server = FakeServer(role: 'admin', userId: 3);
    await openAccounts(tester, server);

    await tester.tap(find.byKey(const Key('user-menu-4')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deactivate'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Deactivate'));
    await tester.pumpAndSettle();

    expect(server.savedUsers.single, {'id': '4', 'method': 'PATCH', 'is_active': false});
    expect(find.text('Jose Rizal is deactivated.'), findsOneWidget);
  });

  testWidgets('teachers do not see account management', (tester) async {
    await tester.pumpWidget(FakeServer().app(signedIn: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Manage accounts'), findsNothing);
  });
}
