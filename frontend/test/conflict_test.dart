import 'dart:convert';

import 'package:anecnotes/api/anecdote_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'offline_test.dart' show offlineClient;

const id = '9a7c2e11-4b3d-4f8a-9e6b-1c2d3e4f5a6b';

/// The server's newer copy: edited online after the phone saved its edit.
Map<String, dynamic> newer() => FakeServer.anecdote(id: id)..['location'] = 'Library'..['updated_at'] = '2026-11-27T10:00:00+00:00';

/// A phone that edited anecdote [id] offline, now back online, with the server holding a newer version.
Future<(FakeServer, dynamic)> phoneWithConflict() async {
  final server = FakeServer()..anecdotes.add(FakeServer.anecdote(id: id)..['updated_at'] = '2026-11-25T08:00:00+00:00');
  final (api, sync) = await offlineClient(server);
  await AnecdoteRepository(api).get(id); // opened online
  server.offline = true;
  await AnecdoteRepository(api).update(id, {'location': 'Canteen'});
  server.offline = false;
  server.conflictOn['/anecdotes/$id'] = newer();
  await sync.syncNow();
  return (server, sync);
}

void main() {
  test('a stale edit is set aside as a conflict, with the base version it was made on', () async {
    final (server, sync) = await phoneWithConflict();
    expect(sync.pending, 0);
    expect(sync.conflicts, hasLength(1));
    final sent = jsonDecode(server.requests.lastWhere((r) => r.method == 'PATCH').body) as Map;
    expect(sent['base_updated_at'], '2026-11-25T08:00:00+00:00');
  });

  test('keep server version: nothing is sent and the phone copy becomes the server one', () async {
    final (server, sync) = await phoneWithConflict();
    final before = server.requests.length;
    await sync.resolveConflict(0, keepServer: true);
    expect(server.requests.length, before);
    expect(sync.conflicts, isEmpty);
    expect((sync.cached('/anecdotes/$id')!['data'] as Map)['location'], 'Library');
  });

  test('use phone version: resent with force', () async {
    final (server, sync) = await phoneWithConflict();
    await sync.resolveConflict(0, keepServer: false);
    final sent = jsonDecode(server.requests.last.body) as Map;
    expect(sent['force'], isTrue);
    expect(sent['location'], 'Canteen');
    expect(sync.conflicts, isEmpty);
  });

  test('records left unsent for days wait for review, then are sent or discarded', () async {
    final server = FakeServer();
    server.localStore.values['anecnotes_outbox'] = jsonEncode([
      {
        'method': 'POST',
        'path': '/anecdotes',
        'body': {'id': id, 'student_id': 101, 'occurred_at': '2026-11-01T09:00:00Z', 'description': 'Old note.'},
        'queued_at': DateTime.now().subtract(const Duration(days: 5)).toUtc().toIso8601String(),
      },
    ]);
    final (api, sync) = await offlineClient(server);
    expect(sync.needsStaleReview, isTrue);
    await sync.syncNow();
    expect(server.requests.where((r) => r.method == 'POST'), isEmpty);

    await sync.approveStale();
    expect(server.requests.where((r) => r.method == 'POST'), hasLength(1));
    expect(sync.pending, 0);
  });

  testWidgets('the conflict screen shows both versions and keeps the server one', (tester) async {
    final (_, sync) = await phoneWithConflict();
    final server = FakeServer();
    server.localStore.values.addAll((sync.store as dynamic).values as Map<String, String>);
    await tester.pumpWidget(await server.offlineApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('conflicts')));
    await tester.pumpAndSettle();
    expect(find.text('Server (newer)'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Canteen'), findsOneWidget);

    await tester.tap(find.byKey(const Key('keep-server')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No conflicts'), findsOneWidget);
  });
}
