import 'package:anecnotes/api/anecdote_repository.dart';
import 'package:anecnotes/auth/auth_controller.dart';
import 'package:anecnotes/offline/app_lock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'offline_test.dart' show offlineClient;

class FakeUnlock implements DeviceUnlock {
  bool answer = false;
  int asked = 0;

  @override
  Future<bool> unlock() async {
    asked++;
    return answer;
  }
}

void main() {
  test('offline, the remembered sign-in works within the limit and then asks to connect', () async {
    final server = FakeServer();
    final (api, sync) = await offlineClient(server);
    final tokens = MemoryTokenStore()..token = 'tok';
    await AuthController(api, tokens).restore(); // online once: profile saved, contact recorded
    server.offline = true;

    final auth = AuthController(api, tokens);
    await auth.restore();
    expect(auth.status, AuthStatus.signedIn);
    expect(auth.offlineDays, 7);

    sync.lastContact = DateTime.now().subtract(const Duration(days: 8));
    final late = AuthController(api, tokens);
    await late.restore();
    expect(late.status, AuthStatus.needsConnection);
    expect(tokens.token, 'tok'); // nothing deleted
  });

  test('a token rejected during sync keeps unsent records for the same teacher only', () async {
    final server = FakeServer();
    final (api, sync) = await offlineClient(server);
    final tokens = MemoryTokenStore()..token = 'tok';
    final auth = AuthController(api, tokens);
    await auth.restore(); // owner = user 1
    server.offline = true;
    await AnecdoteRepository(api).create(studentId: 101, occurredAt: DateTime(2026, 11, 30, 9), description: 'Late.');
    server.offline = false;

    api.token = 'expired'; // the server no longer accepts it
    await sync.syncNow();
    await Future<void>.delayed(Duration.zero); // the forced sign-out completes
    expect(sync.pending, 1); // kept, not dropped as "refused"
    expect(auth.status, AuthStatus.signedOut);

    await auth.signIn('adviser@demo.test', 'right'); // the same teacher again
    expect(sync.pending, 1);
    await sync.syncNow();
    expect(sync.pending, 0);

    await sync.signedInAs(1);
    server.offline = true;
    await AnecdoteRepository(api).create(studentId: 101, occurredAt: DateTime(2026, 11, 30, 9), description: 'Late.');
    await sync.signedInAs(2); // a different teacher signs in on this phone
    expect(sync.pending, 0);
  });

  testWidgets('a remembered sign-in opens behind the phone\'s screen lock', (tester) async {
    final unlock = FakeUnlock();
    await tester.pumpWidget(
      MaterialApp(home: AppLockGate(unlock: unlock, lockedAtStart: true, child: const Text('records'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Anecnotes is locked'), findsOneWidget);
    expect(find.text('records'), findsNothing);
    expect(unlock.asked, 1);

    unlock.answer = true;
    await tester.tap(find.byKey(const Key('unlock')));
    await tester.pumpAndSettle();
    expect(find.text('records'), findsOneWidget);
  });

  testWidgets('signing out on the phone warns that offline use ends', (tester) async {
    final server = FakeServer();
    await tester.pumpWidget(await server.offlineApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.textContaining('unusable offline'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm-signout')));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsWidgets);
  });
}
