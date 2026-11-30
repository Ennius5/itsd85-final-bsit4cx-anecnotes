import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/import_repository.dart';
import '../app_scope.dart';

typedef PickedFile = ({String name, List<int> bytes});

/// Opens the system file picker for one .xlsx file; null when cancelled.
Future<PickedFile?> pickXlsx() async {
  final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['xlsx']);
  if (file == null) return null;
  return (name: file.name, bytes: await file.readAsBytes());
}

/// Admin: import an SF1 class list. Upload, check the preview, then confirm (US-04).
class Sf1ImportScreen extends StatefulWidget {
  const Sf1ImportScreen({super.key, this.pickFile = pickXlsx});

  final Future<PickedFile?> Function() pickFile;

  @override
  State<Sf1ImportScreen> createState() => _Sf1ImportScreenState();
}

class _Sf1ImportScreenState extends State<Sf1ImportScreen> {
  PickedFile? _file;
  Sf1Preview? _preview;
  Sf1ImportResult? _result;
  bool _busy = false;
  String? _error;

  /// Shown when the file does not name its grade level or section.
  bool _askDetails = false;
  final _grade = TextEditingController();
  final _section = TextEditingController();
  String? _gradeError;
  String? _sectionError;

  ImportRepository get _repo => ImportRepository(AppScope.of(context).auth.api);

  @override
  void dispose() {
    _grade.dispose();
    _section.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final file = await widget.pickFile();
    if (file == null) return;
    setState(() {
      _file = file;
      _preview = null;
      _result = null;
      _askDetails = false;
      _grade.clear();
      _section.clear();
    });
    await _upload();
  }

  Future<void> _upload() async {
    final file = _file;
    if (file == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _gradeError = null;
      _sectionError = null;
    });
    try {
      final preview = await _repo.previewSf1(
        file.bytes,
        file.name,
        gradeLevel: int.tryParse(_grade.text.trim()),
        sectionName: _section.text.trim(),
      );
      setState(() => _preview = preview);
    } on ApiException catch (e) {
      setState(() {
        _gradeError = e.fieldError('grade_level');
        _sectionError = e.fieldError('section_name');
        _askDetails = _askDetails || _gradeError != null || _sectionError != null;
        _error = _askDetails ? null : (e.fieldError('file') ?? e.message);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final preview = _preview!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _repo.confirmSf1(preview.importId);
      setState(() => _result = result);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Import SF1 class list')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (result != null)
                _ResultCard(preview: preview!, result: result, onAnother: _choose)
              else ...[
                Text(
                  'Upload the SF1 (School Register) as an .xlsx file. You will see what will be added before anything is saved.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                Row(children: [
                  FilledButton.tonalIcon(
                    key: const Key('choose-file'),
                    onPressed: _busy ? null : _choose,
                    icon: const Icon(Icons.upload_file),
                    label: Text(_file == null ? 'Choose SF1 file' : 'Choose another file'),
                  ),
                  const SizedBox(width: 12),
                  if (_file != null) Expanded(child: Text(_file!.name, overflow: TextOverflow.ellipsis)),
                ]),
                if (_askDetails) ...[
                  const SizedBox(height: 16),
                  const Text('This file does not say which section it is for. Enter it:'),
                  const SizedBox(height: 8),
                  Row(children: [
                    SizedBox(
                      width: 120,
                      child: TextField(
                        key: const Key('grade-level'),
                        controller: _grade,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: 'Grade', errorText: _gradeError, errorMaxLines: 3),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: const Key('section-name'),
                        controller: _section,
                        decoration: InputDecoration(labelText: 'Section', errorText: _sectionError, errorMaxLines: 3),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton(key: const Key('retry-preview'), onPressed: _busy ? null : _upload, child: const Text('Preview')),
                  ),
                ],
                if (_busy) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
                if (preview != null && !_busy) ...[
                  const SizedBox(height: 16),
                  _PreviewSummary(preview: preview),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const Key('confirm-import'),
                    onPressed: preview.learners.isEmpty ? null : _confirm,
                    icon: const Icon(Icons.check),
                    label: Text('Import ${preview.learners.length} learners into ${preview.sectionLabel}'),
                  ),
                  const SizedBox(height: 16),
                  if (preview.errors.isNotEmpty) _ErrorList(errors: preview.errors),
                  _LearnerList(learners: preview.learners),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewSummary extends StatelessWidget {
  const _PreviewSummary({required this.preview});

  final Sf1Preview preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(preview.sectionLabel, style: theme.textTheme.titleLarge),
          Text('School year ${preview.schoolYear} · ${preview.sectionExists ? 'existing section' : 'new section'}'),
          if (preview.yearMismatch)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'The file says ${preview.fileSchoolYear}. Check that this is the right file.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Chip(label: Text('${preview.toAdd} new')),
            Chip(label: Text('${preview.alreadyPresent} already in the system')),
            Chip(
              label: Text('${preview.errors.length} rows skipped'),
              backgroundColor: preview.errors.isEmpty ? null : theme.colorScheme.errorContainer,
            ),
          ]),
        ]),
      ),
    );
  }
}

class _ErrorList extends StatelessWidget {
  const _ErrorList({required this.errors});

  final List<Sf1RowError> errors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Rows that will be skipped', style: theme.textTheme.titleMedium),
      const SizedBox(height: 4),
      for (final e in errors)
        ListTile(
          dense: true,
          leading: Icon(Icons.error_outline, color: theme.colorScheme.error),
          title: Text('Row ${e.row}: ${e.message}'),
        ),
      const Divider(),
    ]);
  }
}

class _LearnerList extends StatelessWidget {
  const _LearnerList({required this.learners});

  final List<Sf1Learner> learners;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Learners (${learners.length})', style: Theme.of(context).textTheme.titleMedium),
      for (final l in learners)
        ListTile(
          dense: true,
          leading: CircleAvatar(radius: 14, child: Text(l.sex)),
          title: Text(l.name),
          subtitle: Text('LRN ${l.lrn} · born ${l.birthdate}'),
          trailing: l.isNew ? const Text('New') : const Text('Already in system'),
        ),
    ]);
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.preview, required this.result, required this.onAnother});

  final Sf1Preview preview;
  final Sf1ImportResult result;
  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.check_circle, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Text('Imported into ${preview.sectionLabel}', style: theme.textTheme.titleMedium),
          ]),
          const SizedBox(height: 8),
          if (result.sectionCreated) const Text('New section created.'),
          Text('${result.studentsCreated} students added, ${result.enrollmentsCreated} enrolled in the section.'),
          if (result.transferred > 0) Text('${result.transferred} moved here from another section (marked transferred there).'),
          const SizedBox(height: 12),
          OutlinedButton(key: const Key('import-another'), onPressed: onAnother, child: const Text('Import another file')),
        ]),
      ),
    );
  }
}
