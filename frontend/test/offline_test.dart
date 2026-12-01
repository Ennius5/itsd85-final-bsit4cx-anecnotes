import 'dart:convert';

import 'package:anecnotes/api/anecdote_repository.dart';
import 'package:anecnotes/api/api_client.dart';
import 'package:anecnotes/api/attendance_repository.dart';
import 'package:anecnotes/auth/auth_controller.dart';
import 'package:anecnotes/offline/offline_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

/// An API client with offline mode, as on Android.
Future<(ApiClient, OfflineSync)> offlineClient(FakeServer server) async {
  final api = ApiClient(httpClient: server.client, baseUri: Uri.parse('http://test/api/v1'))..token = 'tok';
  final sync = OfflineSync(api, server.localStore, autoSync: false);
  await sync.load();
  return (api, sync);
}

void main() {
  phoneFeedbackTests();
  editTests();
  exportTests();
  test('normalizes typed server addresses', () {
    expect(OfflineSync.normalizeServer('abc.trycloudflare.com').toString(), 'https://abc.trycloudflare.com/api/v1');
    expect(OfflineSync.normalizeServer('http://192.168.1.5:8088/').toString(), 'http://192.168.1.5:8088/api/v1');
    expect(OfflineSync.normalizeServer('https://x.test/api').toString(), 'https://x.test/api/v1');
  });

  test('queues an anecdote while offline and sends it once on sync', () async {
    final server = FakeServer();
    final (api, sync) = await offlineClient(server);
    server.offline = true;

    final a = await AnecdoteRepository(api).create(
      studentId: 101,
      occurredAt: DateTime(2026, 11, 30, 9),
      description: 'Arrived late to first period.',
    );
    expect(a.isQueued, isTrue);
    expect(sync.pending, 1);
    expect(sync.online, isFalse);

    server.offline = false;
    await sync.syncNow();

    final posts = server.requests.where((r) => r.method == 'POST' && r.url.path.endsWith('/anecdotes')).toList();
    expect(posts, hasLength(1));
    expect((jsonDecode(posts.single.body) as Map)['id'], a.id);
    expect(sync.pending, 0);
    expect(sync.lastSync, isNotNull);
  });

  test('a queued roll call is sent with the time it was actually sent', () async {
    final server = FakeServer(adviser: true);
    final (api, sync) = await offlineClient(server);
    server.offline = true;

    final saved = await AttendanceRepository(api).save(
      sectionId: 5,
      date: DateTime(2026, 11, 30),
      period: 'am',
      statuses: {1: 'absent'},
    );
    expect(saved.windowOpen, isTrue);
    expect(sync.pending, 1);

    server.offline = false;
    await sync.syncNow();
    final body = jsonDecode(server.requests.lastWhere((r) => r.url.path.endsWith('/attendance-sessions')).body) as Map;
    expect(body['device_sent_at'], isNotNull);
    expect(body['id'], saved.id);
  });

  test('serves the last answer, signs in and finds students while offline; sign-out wipes it', () async {
    final server = FakeServer(adviser: true);
    final (api, sync) = await offlineClient(server);
    final tokens = MemoryTokenStore()..token = 'tok';
    await AuthController(api, tokens).restore(); // online: caches the profile
    await api.get('/sections/5'); // online: caches the class list

    server.offline = true;
    expect((await api.get('/sections/5'))['data'], isNotNull);
    final auth = AuthController(api, tokens);
    await auth.restore();
    expect(auth.status, AuthStatus.signedIn);
    final found = await AnecdoteRepository(api).searchStudents('dela');
    expect(found.map((s) => s.lastName), contains('Dela Cruz'));

    await auth.signOut();
    expect(sync.cached('/auth/me'), isNull);
    expect(server.localStore.values.containsKey('anecnotes_cache'), isFalse);
  });

  testWidgets('the server address can be changed from the sign-in screen', (tester) async {
    final server = FakeServer();
    await tester.pumpWidget(await server.offlineApp(signedIn: false));
    await tester.pumpAndSettle();

    expect(find.text('http://test'), findsOneWidget);
    await tester.tap(find.byKey(const Key('server-address')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('server-field')), 'abc.trycloudflare.com');
    await tester.tap(find.byKey(const Key('server-save')));
    await tester.pumpAndSettle();

    expect(find.text('https://abc.trycloudflare.com'), findsOneWidget);
    expect(server.localStore.values['anecnotes_server'], 'https://abc.trycloudflare.com/api/v1');
  });

  testWidgets('the bar shows offline items waiting and syncs them on tap', (tester) async {
    final server = FakeServer();
    await tester.pumpWidget(await server.offlineApp());
    await tester.pumpAndSettle();
    expect(find.textContaining('Online'), findsOneWidget);

    server.offline = true;
    await AnecdoteRepository(server.sync!.api).create(
      studentId: 101,
      occurredAt: DateTime(2026, 11, 30, 9),
      description: 'Arrived late to first period.',
    );
    await tester.pumpAndSettle();
    expect(find.text('Offline · 1 waiting to sync'), findsOneWidget);

    server.offline = false;
    await tester.tap(find.byKey(const Key('sync-now')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Online · synced'), findsOneWidget);
  });
}

void exportTests() {
  test('warns before an SF2 export while records are unsynced', () async {
    final server = FakeServer();
    final (api, sync) = await offlineClient(server);
    expect(sync.exportWarning(), isNull);

    server.offline = true;
    await AnecdoteRepository(api).create(studentId: 101, occurredAt: DateTime(2026, 11, 30, 9), description: 'Late.');
    expect(sync.exportWarning(), contains('1 record(s) on this phone have not reached the server'));
  });

  testWidgets('the phone app has no SF1 import', (tester) async {
    final server = FakeServer(role: 'admin', userId: 3);
    await tester.pumpWidget(await server.offlineApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Import SF1 class list'), findsNothing);
    expect(find.text('Audit log'), findsOneWidget);
  });
}

void editTests() {
  test('queues edits and resolving of an anecdote opened online, and replays them in order', () async {
    const id = '9a7c2e11-4b3d-4f8a-9e6b-1c2d3e4f5a6b';
    final server = FakeServer()..anecdotes.add(FakeServer.anecdote(id: id));
    final (api, sync) = await offlineClient(server);
    final repo = AnecdoteRepository(api);
    await repo.get(id); // opened while online: saved on the phone

    server.offline = true;
    final edited = await repo.update(id, {'category_override': 'bullying', 'severity_override': 'high'});
    expect(edited.categoryOverride, 'bullying');
    final resolved = await repo.resolve(id, 'Talked with both students.');
    expect(resolved.isOpen, isFalse);
    expect((await repo.get(id)).isOpen, isFalse); // reopened offline: shows the change
    expect(sync.pending, 2);

    server.offline = false;
    await sync.syncNow();
    final sent = server.requests.where((r) => r.method != 'GET').map((r) => '${r.method} ${r.url.path}').toList();
    expect(sent, ['PATCH /api/v1/anecdotes/$id', 'POST /api/v1/anecdotes/$id/resolve']);
    expect(sync.pending, 0);
  });

  test('cannot edit offline an anecdote never opened on this phone', () async {
    final server = FakeServer();
    final (api, sync) = await offlineClient(server);
    server.offline = true;

    await expectLater(
      AnecdoteRepository(api).update('9a7c2e11-4b3d-4f8a-9e6b-1c2d3e4f5a6b', {'description': 'x'}),
      throwsA(isA<ApiException>()),
    );
    expect(sync.pending, 0);
  });
}

void phoneFeedbackTests() {
  test('roll call: a day never opened online starts empty offline, then shows what this phone queued', () async {
    final server = FakeServer(adviser: true);
    final (api, sync) = await offlineClient(server);
    final repo = AttendanceRepository(api);
    server.offline = true;

    expect(await repo.forDate(5, DateTime(2026, 11, 30)), isEmpty);
    await repo.save(sectionId: 5, date: DateTime(2026, 11, 30), period: 'am', statuses: {1: 'late'});
    final again = await repo.forDate(5, DateTime(2026, 11, 30));
    expect(again['am']!.statuses, {1: 'late'});
    expect(again['am']!.windowOpen, isTrue);
  });

  test('an empty roll call is refused on the phone, not queued', () async {
    final server = FakeServer(adviser: true);
    final (api, sync) = await offlineClient(server);
    server.offline = true;

    await expectLater(
      AttendanceRepository(api).save(sectionId: 5, date: DateTime(2026, 11, 30), period: 'am', statuses: {}),
      throwsA(isA<ApiException>()),
    );
    expect(sync.pending, 0);
  });

  test('offline anecdote list: written-on-phone first, then the ones seen online; flagged offline', () async {
    final server = FakeServer()..anecdotes.add(FakeServer.anecdote(id: '9a7c2e11-4b3d-4f8a-9e6b-1c2d3e4f5a6b'));
    final (api, sync) = await offlineClient(server);
    final repo = AnecdoteRepository(api);
    await repo.list(); // online: remembered

    server.offline = true;
    final mine = await repo.create(
      studentId: 101,
      occurredAt: DateTime(2026, 11, 30, 9),
      description: 'Late again.',
      studentName: 'Dela Cruz, Juan',
    );
    final page = await repo.list(query: 'something never searched');
    expect(page.offline, isTrue);
    final all = await repo.list(status: 'open');
    expect(all.items.first.id, mine.id);
    expect(all.items.first.studentName, 'Dela Cruz, Juan');
    expect(all.items.map((a) => a.id), contains('9a7c2e11-4b3d-4f8a-9e6b-1c2d3e4f5a6b'));
    expect((await repo.get(mine.id)).isQueued, isTrue); // openable offline

    server.offline = false;
    await sync.syncNow();
    final body = jsonDecode(server.requests.lastWhere((r) => r.method == 'POST').body) as Map;
    expect(body.keys.where((k) => '$k'.startsWith('_')), isEmpty); // phone-only fields are not sent
  });
}
