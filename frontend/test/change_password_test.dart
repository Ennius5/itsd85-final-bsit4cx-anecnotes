import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Future<void> openDialog(WidgetTester tester, FakeServer server) async {
  await tester.pumpWidget(server.app(signedIn: true));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('account-menu')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Change password'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('changes the password from the account menu', (tester) async {
    final server = FakeServer();
    await openDialog(tester, server);

    await tester.enterText(find.byKey(const Key('current-password')), 'right');
    await tester.enterText(find.byKey(const Key('new-password')), 'New-Passw0rd-2026');
    await tester.enterText(find.byKey(const Key('confirm-password')), 'New-Passw0rd-2026');
    await tester.tap(find.byKey(const Key('save-password')));
    await tester.pumpAndSettle();

    expect(server.requests.last.url.path, endsWith('/auth/password'));
    expect(find.text('Password changed. Your other devices were signed out.'), findsOneWidget);
  });

  testWidgets('shows the server error for a wrong current password', (tester) async {
    await openDialog(tester, FakeServer());

    await tester.enterText(find.byKey(const Key('current-password')), 'wrong');
    await tester.tap(find.byKey(const Key('save-password')));
    await tester.pumpAndSettle();

    expect(find.text('The password is incorrect.'), findsOneWidget);
  });
}
