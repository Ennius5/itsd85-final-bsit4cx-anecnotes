import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/api_client.dart';

/// Small key-value storage. On Android it is encrypted with the Keystore.
abstract class LocalStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureLocalStore implements LocalStore {
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class MemoryLocalStore implements LocalStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Offline mode for the Android app (MVP):
/// - remembers the server address, which changes whenever the temporary tunnel URL changes;
/// - keeps the last answer of the reads a teacher needs (sections, class lists, roll calls, own profile) and serves
///   it when the server cannot be reached;
/// - queues new anecdotes and roll calls made offline and sends them later. Both carry an id made on the phone, so
///   sending one twice never creates a duplicate.
/// Everything is wiped on sign-out except the server address.
class OfflineSync extends ChangeNotifier implements OfflineSupport {
  OfflineSync(this.api, this.store, {this.autoSync = true});

  final ApiClient api;
  final LocalStore store;

  /// Retry the queue every minute. Off in tests, which must not leave timers running.
  final bool autoSync;

  static const _kServer = 'anecnotes_server';
  static const _kCache = 'anecnotes_cache';
  static const _kOutbox = 'anecnotes_outbox';
  static const _kLastSync = 'anecnotes_last_sync';
  static const _kConflicts = 'anecnotes_conflicts';
  static const _kLastContact = 'anecnotes_last_contact';
  static const _kOwner = 'anecnotes_owner';

  /// Unsent records older than this are shown for review before they are sent (e.g. a phone found after days).
  static const staleAfter = Duration(days: 3);
  static const _maxCached = 150;
  static final _cacheable = RegExp(
    r'^/(auth/me|sections(/\d+)?|attendance-sessions|students(/\d+)?|anecdotes(/[0-9a-f-]{36})?)$',
  );

  final _cache = <String, Map<String, dynamic>>{};
  final _outbox = <Map<String, dynamic>>[];

  /// Queued items the server held back because the record changed there since; each is
  /// `{item: <queued item>, server: <current server version>}` and waits for the user's choice.
  final conflicts = <Map<String, dynamic>>[];
  bool _staleApproved = false;

  /// Queued items the server refused (for example a roll call after the correction window), with its reason.
  final failures = <String>[];
  DateTime? lastSync;
  @override
  DateTime? lastContact;
  bool syncing = false;
  Timer? _timer;

  bool get online => api.online.value;
  int get pending => _outbox.length;

  /// Loads the saved state and attaches to [api]. Call once at app start, before restoring the session.
  Future<void> load() async {
    final server = await _read(_kServer);
    if (server != null) api.baseUri = Uri.parse(server);
    final cache = await _read(_kCache);
    if (cache != null) {
      (jsonDecode(cache) as Map<String, dynamic>).forEach((k, v) => _cache[k] = v as Map<String, dynamic>);
    }
    final outbox = await _read(_kOutbox);
    if (outbox != null) _outbox.addAll((jsonDecode(outbox) as List).cast<Map<String, dynamic>>());
    final conflicts = await _read(_kConflicts);
    if (conflicts != null) this.conflicts.addAll((jsonDecode(conflicts) as List).cast<Map<String, dynamic>>());
    final contact = await _read(_kLastContact);
    if (contact != null) lastContact = DateTime.tryParse(contact);
    final last = await _read(_kLastSync);
    if (last != null) lastSync = DateTime.tryParse(last);

    api.offline = this;
    api.onContact = _touch;
    api.online.addListener(_onlineChanged);
    if (autoSync) _timer = Timer.periodic(const Duration(minutes: 1), (_) => pending > 0 ? syncNow() : null);
  }

  /// Records that the server answered (written at most once a minute).
  void _touch() {
    final now = DateTime.now();
    if (lastContact != null && now.difference(lastContact!) < const Duration(minutes: 1)) return;
    lastContact = now;
    store.write(_kLastContact, now.toIso8601String());
  }

  @override
  Future<void> clearCache() async {
    _cache.clear();
    await store.delete(_kCache);
    notifyListeners();
  }

  @override
  Future<void> signedInAs(int userId) async {
    final owner = int.tryParse(await _read(_kOwner) ?? '');
    if (owner != null && owner != userId) await clearData(); // another teacher's unsent records
    await store.write(_kOwner, '$userId');
  }

  void _onlineChanged() {
    notifyListeners();
    if (online && pending > 0 && !syncing) syncNow();
  }

  @override
  void dispose() {
    _timer?.cancel();
    api.online.removeListener(_onlineChanged);
    super.dispose();
  }

  // ---------------------------------------------------------------- server address

  /// Accepts "abc.trycloudflare.com", "http://192.168.1.5:8088", or a full ".../api/v1" URL.
  static Uri normalizeServer(String input) {
    var text = input.trim().replaceAll(RegExp(r'/+$'), '');
    if (!text.contains('://')) text = 'https://$text';
    if (text.endsWith('/api')) text = '$text/v1';
    if (!text.endsWith('/api/v1')) text = '$text/api/v1';
    final uri = Uri.parse(text);
    if (uri.host.isEmpty) throw const FormatException('Enter a server address, e.g. abc.trycloudflare.com');
    return uri;
  }

  /// The address without "/api/v1", for display.
  String get serverLabel => api.baseUri.toString().replaceFirst(RegExp(r'/api/v1$'), '');

  /// Checks that [base] answers `/api/health`. Returns null when it does, or the problem.
  Future<String?> testServer(Uri base) async {
    final root = Uri.parse(base.toString().replaceFirst(RegExp(r'/v1$'), ''));
    try {
      final j = await ApiClient(httpClient: api.httpClient, baseUri: root).get('/health');
      return j['status'] == 'ok' ? null : 'The server answered, but reports a problem (${j['status']}).';
    } on ApiException catch (e) {
      return e.isNetworkError ? 'No Anecnotes server at that address.' : e.message;
    }
  }

  Future<void> setServer(Uri base) async {
    api.baseUri = base;
    await store.write(_kServer, base.toString());
    notifyListeners();
    if (pending > 0) syncNow();
  }

  // ---------------------------------------------------------------- read cache (OfflineSupport)

  @override
  bool caches(String path) => !kIsWeb && _cacheable.hasMatch(path);

  @override
  Map<String, dynamic>? cached(String key) => _cache[key];

  @override
  void remember(String key, Map<String, dynamic> data) {
    _cache.remove(key);
    _cache[key] = data; // most recent last
    while (_cache.length > _maxCached) {
      _cache.remove(_cache.keys.first);
    }
    store.write(_kCache, jsonEncode(_cache));
  }

  /// Students from the class lists seen while online, for the student picker when offline.
  @override
  List<Map<String, dynamic>> searchStudents(String query) {
    final q = query.trim().toLowerCase();
    final found = <int, Map<String, dynamic>>{};
    for (final entry in _cache.entries.where((e) => RegExp(r'^/sections/\d+$').hasMatch(e.key))) {
      final section = entry.value['data'] as Map<String, dynamic>?;
      for (final e in (section?['enrollments'] as List? ?? const []).cast<Map<String, dynamic>>()) {
        final s = e['student'] as Map<String, dynamic>;
        final name = '${s['last_name']}, ${s['first_name']}'.toLowerCase();
        if (e['status'] == 'active' && (q.isEmpty || name.contains(q) || '${s['lrn']}'.contains(q))) {
          found[s['id'] as int] = {...s, 'section': section?['label']};
        }
      }
    }
    return found.values.take(20).toList();
  }

  @override
  List<Map<String, dynamic>> recentAnecdotes() {
    final byId = <String, Map<String, dynamic>>{};
    for (final e in _cache.entries) {
      if (e.key == '/anecdotes' || e.key.startsWith('/anecdotes?')) {
        for (final a in (e.value['data'] as List? ?? const []).cast<Map<String, dynamic>>()) {
          byId.putIfAbsent(a['id'] as String, () => a);
        }
      }
    }
    for (final e in _cache.entries.where((e) => RegExp(r'^/anecdotes/[0-9a-f-]{36}$').hasMatch(e.key))) {
      final a = e.value['data'] as Map<String, dynamic>?;
      if (a != null) byId[a['id'] as String] = a; // the opened copy is the most complete (and has offline edits)
    }
    return byId.values.toList()
      ..sort((a, b) => (b['occurred_at'] as String).compareTo(a['occurred_at'] as String));
  }

  // ---------------------------------------------------------------- outbox

  @override
  List<Map<String, dynamic>> queuedBodies(String path) => [
    for (final item in _outbox)
      if (item['path'] == path && (item['method'] ?? 'POST') == 'POST') item['body'] as Map<String, dynamic>,
  ];

  @override
  Future<void> enqueue(String path, Map<String, dynamic> body, {String method = 'POST'}) async {
    _outbox.add({
      'method': method,
      'path': path,
      'body': body,
      'queued_at': DateTime.now().toUtc().toIso8601String(),
    });
    await store.write(_kOutbox, jsonEncode(_outbox));
    notifyListeners();
  }

  /// When the oldest unsent record is older than [staleAfter]; it is not sent until the user reviews it.
  DateTime? get oldestQueued =>
      _outbox.isEmpty ? null : DateTime.tryParse(_outbox.first['queued_at'] as String? ?? '')?.toLocal();

  bool get needsStaleReview {
    final oldest = oldestQueued;
    return !_staleApproved && oldest != null && DateTime.now().difference(oldest) > staleAfter;
  }

  /// The user chose to send old unsent records.
  Future<void> approveStale() async {
    _staleApproved = true;
    await syncNow();
  }

  /// The user chose to drop all unsent records (the server's data stays as it is).
  Future<void> discardQueue() async {
    _outbox.clear();
    await store.write(_kOutbox, jsonEncode(_outbox));
    notifyListeners();
  }

  /// Sends the queue in order. Stops at the first network error; a refused item is dropped and listed in [failures];
  /// a conflict (`409`) is set aside in [conflicts] for the user to decide.
  Future<void> syncNow() async {
    if (syncing) return;
    if (needsStaleReview) {
      notifyListeners();
      return;
    }
    syncing = true;
    notifyListeners();
    try {
      while (_outbox.isNotEmpty) {
        final item = _outbox.first;
        final path = item['path'] as String;
        // Keys starting with "_" are for display on the phone only.
        final body = Map<String, dynamic>.of(item['body'] as Map<String, dynamic>)
          ..removeWhere((k, _) => k.startsWith('_'));
        if (path == '/attendance-sessions') body['device_sent_at'] = DateTime.now().toUtc().toIso8601String();
        try {
          final j = await api.send(item['method'] as String? ?? 'POST', path, body);
          _afterSent(path, j);
        } on ApiException catch (e) {
          // No connection, or signed out by the server: stop and keep the item for later.
          if (e.isNetworkError || e.isUnauthenticated) break;
          if (e.isConflict) {
            conflicts.add({'item': item, 'server': e.body?['current']});
            await store.write(_kConflicts, jsonEncode(conflicts));
          } else {
            failures.add('${_describe(path)} from ${item['queued_at']}: ${e.message}');
          }
        }
        _outbox.removeAt(0);
        await store.write(_kOutbox, jsonEncode(_outbox));
      }
      if (_outbox.isEmpty) {
        _staleApproved = false;
        lastSync = DateTime.now();
        await store.write(_kLastSync, lastSync!.toIso8601String());
      }
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// Why an SF2 exported now may be incomplete, or null. The SF2 is built on the server, so it only has what synced.
  String? exportWarning() {
    if (pending > 0) {
      final oldest = DateTime.tryParse(_outbox.first['queued_at'] as String? ?? '')?.toLocal();
      final days = oldest == null ? 0 : DateTime.now().difference(oldest).inDays;
      return '$pending record(s) on this phone have not reached the server'
          '${days >= 1 ? ', the oldest from $days day(s) ago' : ''}, so this SF2 will not include them. '
          'Tap "Sync now" on the bar first.';
    }
    if (failures.isNotEmpty) {
      return 'Some records from this phone were refused by the server (see ⚠ on the bar) and are not in this SF2.';
    }
    return null;
  }

  /// After an anecdote edit reached the server: later queued edits of it are now based on this version, and the
  /// phone's copy is replaced by the server's.
  void _afterSent(String path, Map<String, dynamic> response) {
    final data = response['data'];
    final m = RegExp(r'^/anecdotes/([0-9a-f-]{36})').firstMatch(path);
    if (m == null || data is! Map<String, dynamic>) return;
    for (final item in _outbox) {
      final body = item['body'] as Map<String, dynamic>;
      if ((item['path'] as String).startsWith('/anecdotes/${m.group(1)}') && body.containsKey('base_updated_at')) {
        body['base_updated_at'] = data['updated_at'];
      }
    }
    remember('/anecdotes/${m.group(1)}', {'data': data});
  }

  /// The user's decision on conflict [index]: keep the server's version (nothing is sent), or send [body] (the
  /// phone's version, or a per-field merge) with `force`. The server still checks permissions and the correction
  /// window; its refusal is thrown and the conflict stays.
  Future<void> resolveConflict(int index, {required bool keepServer, Map<String, dynamic>? body}) async {
    final conflict = conflicts[index];
    final item = conflict['item'] as Map<String, dynamic>;
    final path = item['path'] as String;
    if (keepServer) {
      final server = conflict['server'];
      final m = RegExp(r'^/anecdotes/([0-9a-f-]{36})').firstMatch(path);
      if (m != null && server is Map<String, dynamic>) remember('/anecdotes/${m.group(1)}', {'data': server});
    } else {
      final send = Map<String, dynamic>.of(body ?? item['body'] as Map<String, dynamic>)
        ..removeWhere((k, _) => k.startsWith('_'))
        ..['force'] = true;
      if (path == '/attendance-sessions') send['device_sent_at'] = DateTime.now().toUtc().toIso8601String();
      final j = await api.send(item['method'] as String? ?? 'POST', path, send);
      _afterSent(path, j);
    }
    conflicts.removeAt(index);
    await store.write(_kConflicts, jsonEncode(conflicts));
    notifyListeners();
  }

  static String _describe(String path) => switch (path) {
    '/anecdotes' => 'New anecdote',
    '/attendance-sessions' => 'Roll call',
    _ when path.endsWith('/resolve') => 'Resolving an anecdote',
    _ => 'Anecdote edit',
  };

  void clearFailures() {
    failures.clear();
    notifyListeners();
  }

  /// On sign-out: forget cached records and unsent items (they belong to the signed-in teacher).
  @override
  Future<void> clearData() async {
    _cache.clear();
    _outbox.clear();
    failures.clear();
    conflicts.clear();
    lastSync = null;
    for (final k in [_kCache, _kOutbox, _kLastSync, _kConflicts, _kOwner]) {
      await store.delete(k);
    }
    notifyListeners();
  }

  Future<String?> _read(String key) async {
    try {
      return await store.read(key);
    } catch (e) {
      debugPrint('Could not read $key: $e');
      return null;
    }
  }
}
