import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import 'api_client.dart';

/// Marks in the order a tap cycles through them (US-07).
const attendanceStatuses = ['present', 'absent', 'late', 'excused'];

const attendanceLabels = {'present': 'Present', 'absent': 'Absent', 'late': 'Late', 'excused': 'Excused'};

const periodLabels = {'whole_day': 'Whole day', 'am': 'Morning', 'pm': 'Afternoon'};

/// A saved roll call for one section, date and period.
class RollCall {
  RollCall.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      sessionDate = j['session_date'] as String,
      period = j['period'] as String,
      takenBy = (j['taken_by'] as Map?)?['name'] as String?,
      editWindowEndsAt = DateTime.parse(j['edit_window_ends_at'] as String),
      clockSkew = j['clock_skew'] as bool,
      statuses = {
        for (final r in j['records'] as List? ?? const []) (r as Map)['enrollment_id'] as int: r['status'] as String,
      };

  final String id;
  final String sessionDate;
  final String period;
  final String? takenBy;
  final DateTime editWindowEndsAt;
  final bool clockSkew;

  /// Enrollment id -> status.
  final Map<int, String> statuses;

  /// The adviser's 15-minute window, by this phone's clock.
  bool get windowOpen => !DateTime.now().isAfter(editWindowEndsAt);
}

class AttendanceRepository {
  AttendanceRepository(this.api);

  final ApiClient api;
  static const _uuid = Uuid();

  static String dateKey(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  /// The roll calls of [sectionId] on [date], keyed by period.
  Future<Map<String, RollCall>> forDate(int sectionId, DateTime date) async {
    final day = dateKey(date);
    final offline = api.offline;
    Map<String, dynamic> j;
    try {
      j = await api.get('/attendance-sessions', query: {'section_id': '$sectionId', 'from': day, 'to': day});
    } on ApiException catch (e) {
      // Offline and this day was never opened online: treat it as "no roll call yet".
      if (!e.isNetworkError || offline == null) rethrow;
      j = {'data': <Object>[]};
    }
    final result = {
      for (final s in j['data'] as List) (s as Map)['period'] as String: RollCall.fromJson(s as Map<String, dynamic>),
    };
    // Roll calls taken on this phone and not yet synced win over the saved server copy.
    for (final b in offline?.queuedBodies('/attendance-sessions') ?? const <Map<String, dynamic>>[]) {
      if (b['section_id'] == sectionId && b['session_date'] == day) {
        result[b['period'] as String] = RollCall.fromJson({...b, 'edit_window_ends_at': b['_edit_window_ends_at'], 'clock_skew': false});
      }
    }
    return result;
  }

  /// Saves a roll call. Pass [existing] to edit it. Throws [ApiException] (403 after the window, 422 without a reason).
  Future<RollCall> save({
    required int sectionId,
    required DateTime date,
    required String period,
    required Map<int, String> statuses,
    RollCall? existing,
    String? reason,
  }) async {
    if (statuses.isEmpty) throw ApiException(422, 'There are no students to mark in this roll call.');
    final now = DateTime.now();
    final body = {
      'id': existing?.id ?? _uuid.v4(),
      'section_id': sectionId,
      'session_date': dateKey(date),
      'period': period,
      'device_time': DateTime.now().toUtc().toIso8601String(),
      'reason': ?reason,
      // For the phone's own copy while offline; not sent to the server.
      '_edit_window_ends_at': (existing?.editWindowEndsAt ?? now.add(const Duration(minutes: 15))).toUtc().toIso8601String(),
      'records': [
        for (final MapEntry(key: enrollmentId, value: status) in statuses.entries)
          {'id': _uuid.v4(), 'enrollment_id': enrollmentId, 'status': status},
      ],
    };
    // Offline on Android: queued; the 15-minute window still runs by this phone's clock.
    final j = await api.postOrQueue('/attendance-sessions', body, () => {
          'data': {
            ...body,
            'edit_window_ends_at': body['_edit_window_ends_at'],
            'clock_skew': false,
          },
        });
    return RollCall.fromJson(j['data'] as Map<String, dynamic>);
  }
}
