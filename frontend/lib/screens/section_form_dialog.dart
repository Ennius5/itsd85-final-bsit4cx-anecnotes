import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/school_repository.dart';
import '../app_scope.dart';

/// Admin: create a section, or rename it and change its adviser. Pops the saved section.
class SectionFormDialog extends StatefulWidget {
  const SectionFormDialog({super.key, this.existing});

  final SectionSummary? existing;

  @override
  State<SectionFormDialog> createState() => _SectionFormDialogState();
}

class _SectionFormDialogState extends State<SectionFormDialog> {
  late final _grade = TextEditingController(text: widget.existing?.gradeLevel.toString() ?? '');
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late int? _adviserId = widget.existing?.adviserId;
  List<StaffMember>? _teachers;
  ApiException? _error;
  bool _saving = false;

  SchoolRepository get _repo => SchoolRepository(AppScope.of(context).auth.api);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final teachers = await _repo.teachers();
        if (mounted) setState(() => _teachers = teachers);
      } on ApiException catch (e) {
        if (mounted) setState(() => _error = e);
      }
    });
  }

  @override
  void dispose() {
    _grade.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await _repo.saveSection(
        id: widget.existing?.id,
        gradeLevel: int.tryParse(_grade.text.trim()) ?? 0,
        name: _name.text.trim(),
        adviserId: _adviserId,
      );
      if (mounted) Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final teachers = _teachers;
    final known = teachers?.any((t) => t.id == _adviserId) ?? false;
    return AlertDialog(
      title: Text(widget.existing == null ? 'New section' : 'Edit section'),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            key: const Key('section-grade'),
            controller: _grade,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'Grade level', errorText: _error?.fieldError('grade_level')),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('section-name'),
            controller: _name,
            decoration: InputDecoration(labelText: 'Section name', errorText: _error?.fieldError('name')),
          ),
          const SizedBox(height: 12),
          if (teachers == null && _error == null)
            const LinearProgressIndicator()
          else
            DropdownButtonFormField<int?>(
              key: const Key('section-adviser'),
              initialValue: known ? _adviserId : null,
              decoration: const InputDecoration(labelText: 'Adviser'),
              items: [
                const DropdownMenuItem(value: null, child: Text('No adviser')),
                for (final t in teachers ?? const <StaffMember>[]) DropdownMenuItem(value: t.id, child: Text(t.name)),
              ],
              onChanged: (v) => setState(() => _adviserId = v),
            ),
          if (_error != null && _error!.errors.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!.message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(key: const Key('save-section'), onPressed: _saving ? null : _save, child: const Text('Save')),
      ],
    );
  }
}
