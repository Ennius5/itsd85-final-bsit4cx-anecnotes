import 'package:uuid/uuid.dart';

import '../models/models.dart';
import 'api_client.dart';

/// Anecdote and student calls. Online-only in M3; the offline outbox wraps this in M4.
class AnecdoteRepository {
  AnecdoteRepository(this._api);

  final ApiClient _api;
  static const _uuid = Uuid();

  /// Offline on Android, page 1 lists anecdotes written on this phone first ("waiting to sync"), then those seen
  /// while online; [Paged.offline] is then true so the screen can say that others may be missing.
  Future<Paged<Anecdote>> list({int page = 1, String? query, String? status, int? studentId}) async {
    final offline = _api.offline;
    Map<String, dynamic> j;
    try {
      j = await _api.get('/anecdotes', query: {
        'page': '$page',
        'per_page': '20',
        if (query != null && query.isNotEmpty) 'q': query,
        'status': ?status,
        if (studentId != null) 'student_id': '$studentId',
      });
    } on ApiException catch (e) {
      if (!e.isNetworkError || offline == null) rethrow;
      j = {'data': <Object>[], 'meta': {'current_page': 1, 'last_page': 1, 'total': 0}};
    }
    final meta = j['meta'] as Map<String, dynamic>;
    final items = [for (final a in j['data'] as List) Anecdote.fromJson(a as Map<String, dynamic>)];
    final isOffline = offline != null && !_api.online.value;
    if (offline != null && page == 1) {
      final q = (query ?? '').toLowerCase();
      bool matches(Anecdote a) =>
          (studentId == null || a.studentId == studentId) &&
          (status == null || a.status == status) &&
          (q.isEmpty || a.studentName.toLowerCase().contains(q) || a.description.toLowerCase().contains(q));
      final extra = [
        for (final b in offline.queuedBodies('/anecdotes').reversed) Anecdote.fromJson(_queuedJson(b)),
        if (isOffline)
          for (final a in offline.recentAnecdotes()) Anecdote.fromJson(a),
      ].where(matches);
      final seen = items.map((a) => a.id).toSet();
      items.insertAll(0, [
        for (final a in extra)
          if (seen.add(a.id)) a,
      ]);
    }
    return Paged(items, meta['current_page'] as int, meta['last_page'] as int, meta['total'] as int, offline: isOffline);
  }

  /// How an anecdote written offline looks until it reaches the server.
  static Map<String, dynamic> _queuedJson(Map<String, dynamic> body) => {
    ...body,
    'student': {'name': body['_student_name']},
    'section': body['_section'],
    'author_id': 0,
    'status': 'open',
    'analysis': {'status': 'pending', 'label': 'Saved on this phone. It will sync when online.'},
  };

  Future<Anecdote> get(String id) async =>
      Anecdote.fromJson((await _api.get('/anecdotes/$id'))['data'] as Map<String, dynamic>);

  /// Creates an anecdote with a client-generated id, so a retry never creates a duplicate.
  Future<Anecdote> create({
    required int studentId,
    required DateTime occurredAt,
    required String description,
    String? location,
    String? actionTaken,
    String? id,
    String? studentName,
    String? section,
  }) async {
    final body = {
      'id': id ?? _uuid.v4(),
      'student_id': studentId,
      'occurred_at': occurredAt.toUtc().toIso8601String(),
      'location': _blankToNull(location),
      'description': description.trim(),
      'action_taken': _blankToNull(actionTaken),
      'device_time': DateTime.now().toUtc().toIso8601String(),
      // For the phone's own list while offline; not sent to the server.
      '_student_name': ?studentName,
      '_section': ?section,
    };
    // Offline on Android: queued, shown as waiting to sync, and openable offline.
    final j = await _api.postOrQueue('/anecdotes', body, () {
      final result = {'data': _queuedJson(body)};
      _api.offline?.remember('/anecdotes/${body['id']}', result);
      return result;
    });
    return Anecdote.fromJson(j['data'] as Map<String, dynamic>);
  }

  /// Offline on Android: queued, and the saved copy of the anecdote is updated so it shows the change.
  Future<Anecdote> update(String id, Map<String, dynamic> changes) async {
    final base = _baseVersion(id);
    final j = await _api.sendOrQueue(
      'PATCH',
      '/anecdotes/$id',
      changes,
      () => _changedOffline(id, changes),
      queuedExtras: {'base_updated_at': ?base},
    );
    return Anecdote.fromJson(j['data'] as Map<String, dynamic>);
  }

  /// The `updated_at` of the copy saved on this phone: what an offline edit is based on.
  String? _baseVersion(String id) => (_api.offline?.cached('/anecdotes/$id')?['data'] as Map?)?['updated_at'] as String?;

  Future<void> delete(String id) => _api.delete('/anecdotes/$id');

  Future<Anecdote> resolve(String id, String note) async {
    final body = {'resolution_note': note};
    final base = _baseVersion(id);
    final j = await _api.sendOrQueue(
      'POST',
      '/anecdotes/$id/resolve',
      body,
      () => _changedOffline(id, {
        'status': 'resolved',
        'resolution_note': note,
        'resolved_at': DateTime.now().toUtc().toIso8601String(),
      }),
      queuedExtras: {'base_updated_at': ?base},
    );
    return Anecdote.fromJson(j['data'] as Map<String, dynamic>);
  }

  /// The saved copy of anecdote [id] with [changes] applied, also saved back; null if it was never opened online.
  Map<String, dynamic>? _changedOffline(String id, Map<String, dynamic> changes) {
    final offline = _api.offline;
    final saved = offline?.cached('/anecdotes/$id')?['data'] as Map<String, dynamic>?;
    if (offline == null || saved == null) return null;
    final result = {'data': {...saved, ...changes}};
    offline.remember('/anecdotes/$id', result);
    return result;
  }

  Future<List<Student>> searchStudents(String query) async {
    try {
      final j = await _api.get('/students', query: {'q': query, 'per_page': '20'});
      return [for (final s in j['data'] as List) Student.fromJson(s as Map<String, dynamic>)];
    } on ApiException catch (e) {
      final offline = _api.offline;
      if (!e.isNetworkError || offline == null) rethrow;
      // Offline: search the class lists seen while online.
      return [for (final s in offline.searchStudents(query)) Student.fromJson(s)];
    }
  }

  static String? _blankToNull(String? v) => v == null || v.trim().isEmpty ? null : v.trim();
}
