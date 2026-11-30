import '../models/models.dart';
import 'api_client.dart';

/// A section in the list (US-06).
class SectionSummary {
  SectionSummary.fromJson(Map<String, dynamic> j)
    : id = j['id'] as int,
      gradeLevel = j['grade_level'] as int,
      name = j['name'] as String,
      label = j['label'] as String,
      adviserId = (j['adviser'] as Map?)?['id'] as int?,
      adviserName = (j['adviser'] as Map?)?['name'] as String?,
      schoolYear = j['school_year'] as String?,
      studentCount = j['student_count'] as int? ?? 0,
      seatRows = j['seat_rows'] as int,
      seatCols = j['seat_cols'] as int;

  final int id;
  final int gradeLevel;
  final String name;
  final String label;
  final int? adviserId;
  final String? adviserName;
  final String? schoolYear;
  final int studentCount;
  final int seatRows;
  final int seatCols;

  String get title => 'Grade $gradeLevel – $name';
}

/// A student as listed in a section.
class Learner {
  Learner.fromJson(Map<String, dynamic> j)
    : id = j['id'] as int,
      lrn = j['lrn'] as String,
      lastName = j['last_name'] as String,
      firstName = j['first_name'] as String,
      middleName = j['middle_name'] as String?,
      sex = j['sex'] as String,
      birthdate = j['birthdate'] as String;

  final int id;
  final String lrn;
  final String lastName;
  final String firstName;
  final String? middleName;
  final String sex;
  final String birthdate;

  String get fullName =>
      '$lastName, $firstName${middleName == null || middleName!.isEmpty ? '' : ' ${middleName![0]}.'}';
}

class Enrollment {
  Enrollment.fromJson(Map<String, dynamic> j)
    : id = j['id'] as int,
      status = j['status'] as String,
      seatRow = j['seat_row'] as int?,
      seatCol = j['seat_col'] as int?,
      learner = Learner.fromJson(j['student'] as Map<String, dynamic>);

  final int id;

  /// 1-based; row 1 is the front of the classroom. Null when unseated.
  final int? seatRow;
  final int? seatCol;

  /// active | transferred | dropped
  final String status;
  final Learner learner;

  bool get isActive => status == 'active';
}

class SectionDetail {
  SectionDetail.fromJson(Map<String, dynamic> j)
    : summary = SectionSummary.fromJson(j),
      enrollments = [
        for (final e in j['enrollments'] as List? ?? const []) Enrollment.fromJson(e as Map<String, dynamic>),
      ];

  final SectionSummary summary;

  /// Males first, then females, by surname; inactive at the end.
  final List<Enrollment> enrollments;
}

class StaffMember {
  StaffMember.fromJson(Map<String, dynamic> j) : id = j['id'] as int, name = j['name'] as String;

  final int id;
  final String name;
}

class SchoolRepository {
  SchoolRepository(this.api);

  final ApiClient api;

  Future<List<SectionSummary>> sections() async {
    final j = await api.get('/sections', query: {'per_page': '100'});
    return [for (final s in j['data'] as List) SectionSummary.fromJson(s as Map<String, dynamic>)];
  }

  Future<SectionDetail> section(int id) async =>
      SectionDetail.fromJson((await api.get('/sections/$id'))['data'] as Map<String, dynamic>);

  Future<SectionSummary> saveSection({int? id, required int gradeLevel, required String name, int? adviserId}) async {
    final body = {'grade_level': gradeLevel, 'name': name, 'adviser_id': adviserId};
    final j = id == null ? await api.post('/sections', body) : await api.patch('/sections/$id', body);
    return SectionSummary.fromJson(j['data'] as Map<String, dynamic>);
  }

  Future<void> deleteSection(int id) => api.delete('/sections/$id');

  /// A 5-minute download link for the SF2 of [month] ("2026-11"), openable without a token.
  Future<Uri> sf2Link(int sectionId, String month) async {
    final j = await api.get('/sections/$sectionId/sf2-link', query: {'month': month});
    return api.baseUri.resolve(j['url'] as String); // the server gives a path; keep this app's host
  }

  /// Replaces the seat plan. [seats] maps enrollment id to (row, col); missing students become unseated.
  Future<void> saveSeatPlan(
    int sectionId, {
    required int rows,
    required int cols,
    required Map<int, (int, int)> seats,
  }) => api.put('/sections/$sectionId/seat-plan', {
    'seat_rows': rows,
    'seat_cols': cols,
    'seats': [
      for (final MapEntry(key: id, value: (r, c)) in seats.entries) {'enrollment_id': id, 'seat_row': r, 'seat_col': c},
    ],
  });

  /// Active teachers, for choosing an adviser. Admins only.
  Future<List<StaffMember>> teachers() async {
    final j = await api.get('/users', query: {'role': 'teacher', 'is_active': '1', 'per_page': '100'});
    return [for (final u in j['data'] as List) StaffMember.fromJson(u as Map<String, dynamic>)];
  }

  Future<Learner> student(int id) async =>
      Learner.fromJson((await api.get('/students/$id'))['data'] as Map<String, dynamic>);

  /// Creates (no [id]) or updates a student. Throws [ApiException] with field errors.
  Future<void> saveStudent({int? id, required Map<String, dynamic> fields}) async {
    if (id == null) {
      await api.post('/students', fields);
    } else {
      await api.patch('/students/$id', fields);
    }
  }

  Future<void> setEnrollmentStatus(int studentId, String status) =>
      api.patch('/students/$studentId', {'enrollment_status': status});

  Future<void> deleteStudent(int id) => api.delete('/students/$id');
}

extension LearnerAsStudent on Learner {
  /// For the anecdote form's student field.
  Student toStudent(String sectionLabel) =>
      Student(id: id, lrn: lrn, lastName: lastName, firstName: firstName, section: sectionLabel);
}
