import 'dart:convert';

import 'package:anecnotes/api/anecdote_repository.dart';
import 'package:anecnotes/api/api_client.dart';
import 'package:anecnotes/auth/auth_controller.dart';
import 'package:anecnotes/app_scope.dart';
import 'package:anecnotes/main.dart';
import 'package:anecnotes/offline/offline_sync.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';

class MemoryTokenStore implements TokenStore {
  String? token;
  @override
  Future<void> clear() async => token = null;
  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String t) async => token = t;
}

/// Storage that fails to read, like a Keystore that was reset.
class BrokenTokenStore extends MemoryTokenStore {
  @override
  Future<String?> read() async => throw Exception('keystore unavailable');
}

/// A tiny in-memory stand-in for the Anecnotes API.
class FakeServer {
  FakeServer({this.role = 'teacher', this.userId = 1, this.adviser = false});

  final String role;
  final int userId;

  /// Signs in as the adviser of 8-Rizal.
  final bool adviser;
  final requests = <http.Request>[];
  final anecdotes = <Map<String, dynamic>>[];
  final confirmedImports = <String>[];

  /// Sections visible to this user, and one section's students.
  late final sections = <Map<String, dynamic>>[if (role != 'teacher' || userId == 1) section()];
  final enrollments = <Map<String, dynamic>>[
    enrollment(7, 'Dela Cruz', 'Juan', 'M'),
    enrollment(8, 'Reyes', 'Ana', 'F'),
    enrollment(9, 'Abad', 'Pedro', 'M', status: 'transferred'),
  ];
  final savedStudents = <Map<String, dynamic>>[];
  final savedUsers = <Map<String, dynamic>>[];
  final savedSections = <Map<String, dynamic>>[];
  final savedSeatPlans = <Map<String, dynamic>>[];

  /// Saved roll calls as the API returns them; posted bodies in [attendancePosts].
  final rollCalls = <Map<String, dynamic>>[];
  final attendancePosts = <Map<String, dynamic>>[];

  /// Behavior flags; PATCH bodies are recorded in [flagReviews].
  final flags = <Map<String, dynamic>>[
    {
      'id': 12,
      'student': {'id': 7, 'last_name': 'Dela Cruz', 'first_name': 'Juan', 'section': '8-Rizal'},
      'category': 'attendance_tardiness',
      'trigger': 'count_rule',
      'anecdote_count': 3,
      'window_start': '2026-11-20',
      'window_end': '2026-11-27',
      'status': 'pending',
      'review_note': null,
      'reviewed_at': null,
      'created_at': '2026-11-27T08:00:00Z',
    },
  ];
  final flagReviews = <Map<String, dynamic>>[];

  /// School days the student has been absent in a row (student attendance card).
  int absenceStreak = 0;

  static Map<String, dynamic> rollCall({
    String id = 'rc-1',
    String period = 'whole_day',
    Map<int, String> statuses = const {},
    Duration windowLeft = const Duration(minutes: 10),
  }) => {
    'id': id,
    'section_id': 5,
    'session_date': DateFormat('yyyy-MM-dd').format(DateTime.now()),
    'period': period,
    'taken_by': {'id': 1, 'name': 'Maria Santos'},
    'edit_window_ends_at': DateTime.now().toUtc().add(windowLeft).toIso8601String(),
    'clock_skew': false,
    'records': [
      for (final MapEntry(:key, :value) in statuses.entries) {'id': 'r$key', 'enrollment_id': key, 'status': value},
    ],
  };

  static Map<String, dynamic> section({int id = 5, String name = 'Rizal', int? adviserId = 1}) => {
    'id': id,
    'school_year_id': 1,
    'grade_level': 8,
    'name': name,
    'label': '8-$name',
    'adviser_id': adviserId,
    'adviser': adviserId == null ? null : {'id': adviserId, 'name': 'Maria Santos'},
    'school_year': '2026-2027',
    'student_count': 2,
    'seat_rows': 6,
    'seat_cols': 7,
  };

  static Map<String, dynamic> enrollment(int id, String last, String first, String sex, {String status = 'active'}) => {
    'id': id + 100,
    'status': status,
    'seat_row': null,
    'seat_col': null,
    'enrolled_on': '2026-06-15',
    'student': {
      'id': id,
      'lrn': '99990000000$id',
      'last_name': last,
      'first_name': first,
      'middle_name': null,
      'sex': sex,
      'birthdate': '2012-05-01',
    },
  };

  static Map<String, dynamic> sf1Preview({String section = 'Sampaguita', String? fileYear = '2026-2027'}) => {
    'import_id': 'imp-1',
    'school_year': {'id': 1, 'name': '2026-2027'},
    'file_school_year': fileYear,
    'section': {'id': null, 'grade_level': 8, 'name': section, 'exists': false},
    'to_add': 1,
    'already_present': 1,
    'errors': [
      {'row': 9, 'message': 'LRN must be 12 digits.'},
    ],
    'learners': [
      {
        'row': 7,
        'lrn': '999900001001',
        'name': 'Bautista, Kenneth Diaz',
        'sex': 'M',
        'birthdate': '2012-11-19',
        'status': 'new',
      },
      {
        'row': 8,
        'lrn': '999900001002',
        'name': 'Reyes, Maria Cruz',
        'sex': 'F',
        'birthdate': '2012-06-16',
        'status': 'already_present',
      },
    ],
    'expires_at': '2026-11-30T10:00:00+00:00',
  };

  static Map<String, dynamic> anecdote({
    String id = 'a1',
    int authorId = 1,
    String status = 'open',
    Map<String, dynamic>? analysis,
    String description = 'Pushed a classmate during recess and called him names.',
  }) => {
    'id': id,
    'student_id': 7,
    'student': {'id': 7, 'name': 'Dela Cruz, Juan', 'lrn': '999900000001'},
    'section': '8-Rizal',
    'author_id': authorId,
    'author': 'Maria Santos',
    'occurred_at': '2026-11-23T02:15:00Z',
    'location': 'Canteen',
    'description': description,
    'action_taken': null,
    'category_override': null,
    'severity_override': null,
    'status': status,
    'resolved_by': null,
    'resolved_at': null,
    'resolution_note': null,
    'analysis':
        analysis ??
        {
          'status': 'done',
          'category': 'aggression_bullying',
          'severity': 'medium',
          'confidence': 0.82,
          'label': 'AI suggestion',
        },
  };

  /// Simulates no connection: every request fails like a dropped network.
  bool offline = false;

  /// Path (without /api/v1) -> the server's newer version, answered with 409 until the request has `force`.
  final conflictOn = <String, Map<String, dynamic>>{};

  /// Offline mode for tests that use [offlineApp].
  final localStore = MemoryLocalStore();
  OfflineSync? sync;

  late final client = MockClient((request) async {
    if (offline) throw http.ClientException('No route to host');
    requests.add(request);
    // Sync conflict: the server has a newer version of this record (unless the user forced theirs).
    final newer = conflictOn[request.url.path.replaceFirst('/api/v1', '')];
    if (newer != null && request.method != 'GET' && !request.body.contains('"force":true')) {
      return http.Response(jsonEncode({'message': 'Changed on the server.', 'current': newer}), 409,
          headers: {'content-type': 'application/json'});
    }
    if (request.url.path == '/api/health') {
      return http.Response(jsonEncode({'status': 'ok', 'commit': 'abc'}), 200, headers: {'content-type': 'application/json'});
    }
    final path = request.url.path.replaceFirst('/api/v1', '');
    final isJson = request.headers['content-type']?.startsWith('application/json') ?? false;
    final body = request.body.isEmpty || !isJson
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;

    http.Response json(Object data, [int status = 200]) =>
        http.Response(jsonEncode(data), status, headers: {'content-type': 'application/json'});

    if (path == '/auth/login') {
      if (body['password'] != 'right') return json({'message': 'These credentials do not match our records.'}, 401);
      return json({'token': 'tok', 'user': _user()});
    }
    if (request.headers['Authorization'] != 'Bearer tok') return json({'message': 'Unauthenticated.'}, 401);
    if (path == '/auth/me') {
      return json({
        ..._user(),
        'advised_sections': [
          if (adviser) {'id': 5, 'label': '8-Rizal'},
        ],
      });
    }
    if (path == '/auth/logout') return http.Response('', 204);
    if (path == '/behavior-flags') {
      final status = request.url.queryParameters['status'];
      final list = flags.where((f) => status == null || f['status'] == status).toList();
      return json({
        'data': list,
        'meta': {'current_page': 1, 'last_page': 1, 'total': list.length},
      });
    }
    final flagMatch = RegExp(r'^/behavior-flags/(\d+)$').firstMatch(path);
    if (flagMatch != null) {
      final f = flags.firstWhere((x) => '${x['id']}' == flagMatch.group(1));
      if (request.method == 'PATCH') {
        flagReviews.add(body);
        f['status'] = body['status'];
        f['review_note'] = body['review_note'];
      }
      return json({
        'data': {
          ...f,
          'reviewed_by': f['status'] == 'pending' ? null : {'id': userId, 'name': 'Guidance Counselor'},
          'anecdotes': [
            {
              'id': 'a1',
              'occurred_at': '2026-11-20T07:50:00Z',
              'location': 'Gate',
              'description': 'Arrived at 7:52 AM.',
              'author': 'Maria Santos',
            },
            {
              'id': 'a2',
              'occurred_at': '2026-11-25T07:55:00Z',
              'location': 'Classroom',
              'description': 'Late to first period.',
              'author': 'Maria Santos',
            },
          ],
          'summary': {
            'label': 'AI-generated, verify against the records',
            'provider': 'groq',
            'model': 'qwen/qwen3.8-27b',
            'outcome': 'ok',
            'sentences': [
              {
                'text': 'Juan arrived late twice in one week.',
                'sources': [1, 2],
              },
            ],
          },
        },
      });
    }
    if (path == '/stats') {
      final section = request.url.queryParameters['section_id'];
      return json({
        'data': {
          'section_id': section == null ? null : int.parse(section),
          'sections': [
            {'id': 5, 'label': 'Grade 8 - Rizal'},
            {'id': 6, 'label': 'Grade 9 - Bonifacio'},
          ],
          'top_categories': [
            {'category': section == null ? 'attendance_tardiness' : 'aggression_bullying', 'count': 3},
          ],
          'attendance': [
            {
              'section_id': 5,
              'section': 'Grade 8 - Rizal',
              'month': '2026-11',
              'present': 30,
              'late': 6,
              'absent': 4,
              'excused': 0,
              'rate': 0.9,
            },
          ],
          'anecdotes': [
            {'month': '2026-11', 'category': 'attendance_tardiness', 'count': 3},
          ],
          'flags': {'pending': 2, 'confirmed': 1, 'dismissed': 1},
        },
      });
    }
    if (path == '/audit-logs') {
      final action = request.url.queryParameters['action'];
      final all = [
        {
          'id': 2,
          'user': {'id': 3, 'name': 'Admin'},
          'action': 'sf2_exported',
          'record': 'section 5',
          'old_values': null,
          'new_values': {'month': '2026-11'},
          'ip_address': '10.0.0.9',
          'created_at': '2026-11-30T09:00:00Z',
        },
        {
          'id': 1,
          'user': {'id': 1, 'name': 'Maria Santos'},
          'action': 'attendance_edited',
          'record': 'attendancesession rc-1',
          'old_values': {
            'statuses': {'107': 'absent'},
          },
          'new_values': {
            'statuses': {'107': 'late'},
          },
          'ip_address': '10.0.0.5',
          'created_at': '2026-11-30T07:40:00Z',
        },
      ];
      final list = action == null ? all : all.where((e) => e['action'] == action).toList();
      return json({
        'data': list,
        'meta': {'current_page': 1, 'last_page': 1, 'total': list.length},
        'actions': ['attendance_edited', 'sf2_exported'],
      });
    }
    if (path == '/auth/password') {
      if (body['current_password'] != 'right') {
        return json({
          'message': 'Invalid.',
          'errors': {
            'current_password': ['The password is incorrect.'],
          },
        }, 422);
      }
      return http.Response('', 204);
    }
    if (path == '/imports/sf1') {
      final form = request.body;
      if (form.contains('filename="prices.xlsx"')) {
        return json({
          'message': 'Not an SF1.',
          'errors': {
            'file': ['This does not look like an SF1: no "LRN" column header was found.'],
          },
        }, 422);
      }
      if (form.contains('filename="nosection.xlsx"') && !form.contains('name="section_name"')) {
        return json({
          'message': 'The grade level was not found in the file; enter it.',
          'errors': {
            'grade_level': ['The grade level was not found in the file; enter it.'],
            'section_name': ['The section was not found in the file; enter it.'],
          },
        }, 422);
      }
      final section = RegExp(r'name="section_name"\r\n\r\n([^\r]*)').firstMatch(form)?.group(1);
      return json(sf1Preview(section: section ?? 'Sampaguita'));
    }
    final confirm = RegExp(r'^/imports/sf1/([^/]+)/confirm$').firstMatch(path);
    if (confirm != null) {
      confirmedImports.add(confirm.group(1)!);
      return json({
        'section_id': 5,
        'section_created': true,
        'students_created': 1,
        'enrollments_created': 2,
        'transferred': 0,
      });
    }
    if (path == '/sections' && request.method == 'GET') {
      return json({
        'data': sections,
        'meta': {'current_page': 1, 'last_page': 1, 'total': sections.length},
      });
    }
    if (path == '/sections' && request.method == 'POST') {
      savedSections.add(body);
      final s = section(id: 6, name: body['name'] as String, adviserId: body['adviser_id'] as int?);
      sections.add(s);
      return json({'data': s}, 201);
    }
    if (path == '/attendance-sessions' && request.method == 'GET') {
      return json({'data': rollCalls});
    }
    if (path == '/attendance-sessions' && request.method == 'POST') {
      attendancePosts.add(body);
      final i = rollCalls.indexWhere((r) => r['id'] == body['id'] || r['period'] == body['period']);
      if (i >= 0) {
        final closed = DateTime.parse(rollCalls[i]['edit_window_ends_at'] as String).isBefore(DateTime.now());
        if (closed && role != 'admin') {
          return json({
            'message': 'The 15-minute correction window for this roll call has closed. Ask an admin to change it.',
          }, 403);
        }
        if (closed && body['reason'] == null) {
          return json({
            'message': 'Reason required.',
            'errors': {
              'reason': ['Give a reason.'],
            },
          }, 422);
        }
      }
      final saved = rollCall(
        id: body['id'] as String,
        period: body['period'] as String,
        statuses: {for (final r in body['records'] as List) (r as Map)['enrollment_id'] as int: r['status'] as String},
        windowLeft: i >= 0
            ? DateTime.parse(rollCalls[i]['edit_window_ends_at'] as String).difference(DateTime.now())
            : const Duration(minutes: 15),
      );
      if (i >= 0) {
        rollCalls[i] = saved;
      } else {
        rollCalls.add(saved);
      }
      return json({'data': saved}, i >= 0 ? 200 : 201);
    }
    if (RegExp(r'^/sections/\d+/sf2-link$').hasMatch(path)) {
      return json({'url': '/api/v1/sf2-download/5?month=${request.url.queryParameters['month']}&signature=abc'});
    }
    if (RegExp(r'^/sections/\d+/seat-plan$').hasMatch(path)) {
      savedSeatPlans.add(body);
      return http.Response('', 204);
    }
    final sectionMatch = RegExp(r'^/sections/(\d+)$').firstMatch(path);
    if (sectionMatch != null) {
      final s = sections.firstWhere((x) => '${x['id']}' == sectionMatch.group(1));
      if (request.method == 'PATCH') {
        savedSections.add(body);
        s.addAll(section(id: s['id'] as int, name: body['name'] as String, adviserId: body['adviser_id'] as int?));
      }
      return json({
        'data': {...s, 'enrollments': enrollments},
      });
    }
    if (RegExp(r'^/students/\d+/attendance$').hasMatch(path)) {
      if (role == 'teacher' && !adviser) return json({'message': 'Forbidden.'}, 403);
      return json({
        'data': {
          'from': '2026-09-01',
          'to': '2026-11-30',
          'absence_streak': absenceStreak,
          'absence_streak_alert': 3,
          'counts': {'present': 40, 'late': 2, 'absent': 3, 'excused': 0},
          'rate': 0.933,
          'records': [
            {'date': '2026-11-25', 'period': 'am', 'status': 'absent', 'section': 'Grade 8 - Rizal'},
          ],
        },
      });
    }
    final userMatch = RegExp(r'^/users(?:/(\d+))?$').firstMatch(path);
    if (userMatch != null && request.method != 'GET') {
      savedUsers.add({'id': userMatch.group(1), 'method': request.method, ...body});
      return json({
        'data': {'id': 9, 'name': 'X', 'email': 'x@demo.test', 'role': 'teacher', 'is_active': true, ...body},
      }, request.method == 'POST' ? 201 : 200);
    }
    if (path == '/users') {
      return json({
        'data': [
          {'id': 1, 'name': 'Maria Santos', 'email': 'adviser@demo.test', 'role': 'teacher', 'is_active': true},
          {'id': 4, 'name': 'Jose Rizal', 'email': 'jose@demo.test', 'role': 'teacher', 'is_active': true},
        ],
        'meta': {'current_page': 1, 'last_page': 1, 'total': 2},
      });
    }
    final studentMatch = RegExp(r'^/students(?:/(\d+))?$').firstMatch(path);
    if (studentMatch != null && request.method != 'GET') {
      savedStudents.add({'id': studentMatch.group(1), 'method': request.method, ...body});
      if (request.method == 'DELETE') return http.Response('', 204);
      return json({'data': enrollments.first['student']}, request.method == 'POST' ? 201 : 200);
    }
    if (studentMatch?.group(1) != null) {
      final e = enrollments.firstWhere((x) => '${(x['student'] as Map)['id']}' == studentMatch!.group(1));
      return json({'data': e['student']});
    }
    if (path == '/students') {
      return json({
        'data': [
          {'id': 7, 'lrn': '999900000001', 'last_name': 'Dela Cruz', 'first_name': 'Juan', 'section': '8-Rizal'},
        ],
        'meta': {'current_page': 1, 'last_page': 1, 'total': 1},
      });
    }
    if (path == '/anecdotes' && request.method == 'GET') {
      final sid = request.url.queryParameters['student_id'];
      final list = sid == null ? anecdotes : anecdotes.where((a) => '${a['student_id']}' == sid).toList();
      return json({
        'data': list,
        'meta': {'current_page': 1, 'last_page': 1, 'total': list.length},
      });
    }
    if (path == '/anecdotes' && request.method == 'POST') {
      final a = anecdote(
        id: body['id'] as String,
        authorId: userId,
        description: body['description'] as String,
        analysis: {'status': 'pending', 'label': 'Analysis pending'},
      );
      anecdotes.insert(0, a);
      return json({'data': a}, 201);
    }
    final match = RegExp(r'^/anecdotes/([^/]+)(/resolve)?$').firstMatch(path);
    if (match != null) {
      final a = anecdotes.firstWhere((x) => x['id'] == match.group(1));
      if (match.group(2) != null) {
        a['status'] = 'resolved';
        a['resolution_note'] = body['resolution_note'];
      } else if (request.method == 'PATCH') {
        a.addAll(body);
      } else if (request.method == 'DELETE') {
        anecdotes.remove(a);
        return http.Response('', 204);
      }
      return json({'data': a});
    }
    return json({'message': 'Record not found.'}, 404);
  });

  Map<String, dynamic> _user() => {
    'id': userId,
    'name': 'Maria Santos',
    'email': 'adviser@demo.test',
    'role': role,
    'is_active': true,
  };

  /// One screen, signed in, wired to this fake server.
  Widget screen(Widget child) {
    final api = ApiClient(httpClient: client, baseUri: Uri.parse('http://test/api/v1'))..token = 'tok';
    final auth = AuthController(api, MemoryTokenStore());
    return AppScope(
      auth: auth,
      anecdotes: AnecdoteRepository(api),
      child: MaterialApp(home: child),
    );
  }

  /// Builds the app wired to this fake server.
  Widget app({TokenStore? store, bool signedIn = false}) {
    final api = ApiClient(httpClient: client, baseUri: Uri.parse('http://test/api/v1'));
    final tokens = store ?? MemoryTokenStore();
    if (signedIn && tokens is MemoryTokenStore) tokens.token = 'tok';
    final auth = AuthController(api, tokens)..restore();
    return AnecnotesApp(auth: auth, anecdotes: AnecdoteRepository(api));
  }

  /// The Android app: offline mode on, connection bar visible. Signed in with a saved token.
  Future<Widget> offlineApp({bool signedIn = true}) async {
    final api = ApiClient(httpClient: client, baseUri: Uri.parse('http://test/api/v1'));
    sync = OfflineSync(api, localStore, autoSync: false);
    await sync!.load();
    final tokens = MemoryTokenStore();
    if (signedIn) tokens.token = 'tok';
    final auth = AuthController(api, tokens);
    await auth.restore();
    return AnecnotesApp(auth: auth, anecdotes: AnecdoteRepository(api), sync: sync);
  }
}
