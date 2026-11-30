import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api/api_client.dart';
import '../api/school_repository.dart';
import '../app_scope.dart';

/// Admin: add a student to a section, or edit one. Pops true when saved.
class StudentFormScreen extends StatefulWidget {
  const StudentFormScreen({super.key, required this.section, this.existing});

  final SectionSummary section;
  final Learner? existing;

  @override
  State<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends State<StudentFormScreen> {
  late final _lrn = TextEditingController(text: widget.existing?.lrn);
  late final _last = TextEditingController(text: widget.existing?.lastName);
  late final _first = TextEditingController(text: widget.existing?.firstName);
  late final _middle = TextEditingController(text: widget.existing?.middleName);
  late String _sex = widget.existing?.sex ?? 'M';
  late DateTime? _birthdate = widget.existing == null ? null : DateTime.parse(widget.existing!.birthdate);
  ApiException? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_lrn, _last, _first, _middle]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthdate ?? DateTime(now.year - 13, 6, 1),
      firstDate: DateTime(now.year - 30),
      lastDate: now,
    );
    if (picked != null) setState(() => _birthdate = picked);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await SchoolRepository(AppScope.of(context).auth.api).saveStudent(
        id: widget.existing?.id,
        fields: {
          'lrn': _lrn.text.trim(),
          'last_name': _last.text.trim(),
          'first_name': _first.text.trim(),
          'middle_name': _middle.text.trim().isEmpty ? null : _middle.text.trim(),
          'sex': _sex,
          if (_birthdate != null) 'birthdate': DateFormat('yyyy-MM-dd').format(_birthdate!),
          if (widget.existing == null) 'section_id': widget.section.id,
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final err = _error;
    InputDecoration deco(String label, String field) => InputDecoration(labelText: label, errorText: err?.fieldError(field));
    final birthError = err?.fieldError('birthdate');

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Add student to ${widget.section.label}' : 'Edit student'),
        actions: [TextButton(key: const Key('save-student'), onPressed: _saving ? null : _save, child: const Text('Save'))],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextField(key: const Key('student-lrn'), controller: _lrn, keyboardType: TextInputType.number, maxLength: 12, decoration: deco('LRN (12 digits)', 'lrn')),
            TextField(key: const Key('student-last'), controller: _last, decoration: deco('Last name', 'last_name')),
            const SizedBox(height: 12),
            TextField(key: const Key('student-first'), controller: _first, decoration: deco('First name', 'first_name')),
            const SizedBox(height: 12),
            TextField(key: const Key('student-middle'), controller: _middle, decoration: deco('Middle name (optional)', 'middle_name')),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'M', label: Text('Male')),
                ButtonSegment(value: 'F', label: Text('Female')),
              ],
              selected: {_sex},
              onSelectionChanged: (s) => setState(() => _sex = s.first),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              key: const Key('student-birthdate'),
              onPressed: _pickDate,
              icon: const Icon(Icons.cake_outlined),
              label: Text(_birthdate == null ? 'Birth date' : 'Born ${DateFormat('MMM d, yyyy').format(_birthdate!)}'),
            ),
            if (birthError != null)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text(birthError, style: TextStyle(color: Theme.of(context).colorScheme.error))),
            if (err != null && err.errors.isEmpty)
              Padding(padding: const EdgeInsets.only(top: 12), child: Text(err.message, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ]),
        ),
      ),
    );
  }
}
