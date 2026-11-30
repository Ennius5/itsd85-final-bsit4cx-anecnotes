import 'api_client.dart';

class Sf1Learner {
  Sf1Learner.fromJson(Map<String, dynamic> j)
      : row = j['row'] as int,
        lrn = j['lrn'] as String,
        name = j['name'] as String,
        sex = j['sex'] as String,
        birthdate = j['birthdate'] as String,
        isNew = j['status'] == 'new';

  final int row;
  final String lrn;
  final String name;
  final String sex;
  final String birthdate;
  final bool isNew;
}

class Sf1RowError {
  Sf1RowError.fromJson(Map<String, dynamic> j)
      : row = j['row'] as int,
        message = j['message'] as String;

  final int row;
  final String message;
}

/// What the server read from an uploaded SF1, before anything is saved (US-04).
class Sf1Preview {
  Sf1Preview.fromJson(Map<String, dynamic> j)
      : importId = j['import_id'] as String,
        schoolYear = (j['school_year'] as Map)['name'] as String,
        fileSchoolYear = j['file_school_year'] as String?,
        gradeLevel = (j['section'] as Map)['grade_level'] as int,
        sectionName = (j['section'] as Map)['name'] as String,
        sectionExists = (j['section'] as Map)['exists'] as bool,
        toAdd = j['to_add'] as int,
        alreadyPresent = j['already_present'] as int,
        errors = [for (final e in j['errors'] as List) Sf1RowError.fromJson(e as Map<String, dynamic>)],
        learners = [for (final l in j['learners'] as List) Sf1Learner.fromJson(l as Map<String, dynamic>)];

  final String importId;
  final String schoolYear;
  final String? fileSchoolYear;
  final int gradeLevel;
  final String sectionName;
  final bool sectionExists;
  final int toAdd;
  final int alreadyPresent;
  final List<Sf1RowError> errors;
  final List<Sf1Learner> learners;

  String get sectionLabel => 'Grade $gradeLevel – $sectionName';

  /// The file names a different school year than the one it will be imported into.
  bool get yearMismatch => fileSchoolYear != null && fileSchoolYear != schoolYear;
}

class Sf1ImportResult {
  Sf1ImportResult.fromJson(Map<String, dynamic> j)
      : sectionCreated = j['section_created'] as bool,
        studentsCreated = j['students_created'] as int,
        enrollmentsCreated = j['enrollments_created'] as int,
        transferred = j['transferred'] as int;

  final bool sectionCreated;
  final int studentsCreated;
  final int enrollmentsCreated;
  final int transferred;
}

class ImportRepository {
  ImportRepository(this.api);

  final ApiClient api;

  /// Throws [ApiException]; a 422 may ask for `grade_level` or `section_name`.
  Future<Sf1Preview> previewSf1(List<int> bytes, String filename, {int? gradeLevel, String? sectionName}) async =>
      Sf1Preview.fromJson(await api.upload(
        '/imports/sf1',
        field: 'file',
        bytes: bytes,
        filename: filename,
        fields: {
          if (gradeLevel != null) 'grade_level': '$gradeLevel',
          if (sectionName != null && sectionName.isNotEmpty) 'section_name': sectionName,
        },
      ));

  Future<Sf1ImportResult> confirmSf1(String importId) async =>
      Sf1ImportResult.fromJson(await api.post('/imports/sf1/$importId/confirm'));
}
