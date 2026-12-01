import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api/api_client.dart';
import '../api/school_repository.dart';
import '../app_scope.dart';
import '../models/models.dart';
import 'anecdote_detail_screen.dart';
import 'anecdote_form_screen.dart';
import 'student_form_screen.dart';

/// A student's details and the anecdotes this user may see about them.
class StudentScreen extends StatefulWidget {
  const StudentScreen({super.key, required this.learner, required this.section, this.enrollmentStatus = 'active'});

  final Learner learner;
  final SectionSummary section;
  final String enrollmentStatus;

  @override
  State<StudentScreen> createState() => _StudentScreenState();
}

class _StudentScreenState extends State<StudentScreen> {
  late Learner _learner = widget.learner;
  List<Anecdote>? _anecdotes;
  int _total = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  /// Attendance summary; stays null (card hidden) for users who may not see it.
  Map<String, dynamic>? _attendance;

  Future<void> _loadAttendance() async {
    try {
      final j = await AppScope.of(context).auth.api.get('/students/${_learner.id}/attendance');
      if (mounted) setState(() => _attendance = j['data'] as Map<String, dynamic>);
    } on ApiException {
      // 403 for teachers who do not advise this student: no card.
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    _loadAttendance();
    try {
      final page = await AppScope.of(context).anecdotes.list(studentId: _learner.id);
      if (mounted) {
        setState(() {
          _anecdotes = page.items;
          _total = page.total;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _newAnecdote() async {
    final created = await Navigator.of(context).push<Anecdote>(MaterialPageRoute(
      builder: (_) => AnecdoteFormScreen(student: _learner.toStudent(widget.section.label)),
    ));
    if (created != null) _load();
  }

  Future<void> _menu(String action) async {
    final repo = SchoolRepository(AppScope.of(context).auth.api);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      switch (action) {
        case 'edit':
          final saved = await navigator.push<bool>(MaterialPageRoute(
            builder: (_) => StudentFormScreen(section: widget.section, existing: _learner),
          ));
          if (saved == true) {
            final fresh = await repo.student(_learner.id);
            setState(() => _learner = fresh);
            messenger.showSnackBar(const SnackBar(content: Text('Student updated.')));
          }
        case 'transferred' || 'dropped':
          if (!await _confirm('Mark ${_learner.fullName} as $action?', 'Their records are kept; they leave this section\'s list.')) return;
          await repo.setEnrollmentStatus(_learner.id, action);
          messenger.showSnackBar(SnackBar(content: Text('Marked $action.')));
          navigator.pop();
        case 'delete':
          if (!await _confirm('Delete ${_learner.fullName}?', 'The student is hidden everywhere. Anecdotes and attendance are kept.')) return;
          await repo.deleteStudent(_learner.id);
          messenger.showSnackBar(const SnackBar(content: Text('Student deleted.')));
          navigator.pop();
      }
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancel')),
            FilledButton(key: const Key('confirm'), onPressed: () => Navigator.of(c).pop(true), child: const Text('Confirm')),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).auth.user!;
    final theme = Theme.of(context);
    final l = _learner;
    final anecdotes = _anecdotes;
    final fmt = DateFormat('MMM d, yyyy');

    return Scaffold(
      appBar: AppBar(
        title: Text(l.fullName),
        actions: [
          if (user.isAdmin)
            PopupMenuButton<String>(
              key: const Key('student-menu'),
              onSelected: _menu,
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit details')),
                if (widget.enrollmentStatus == 'active') ...const [
                  PopupMenuItem(value: 'transferred', child: Text('Mark transferred out')),
                  PopupMenuItem(value: 'dropped', child: Text('Mark dropped')),
                ],
                const PopupMenuItem(value: 'delete', child: Text('Delete student')),
              ],
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('student-new-anecdote'),
        heroTag: 'fab-student',
        onPressed: _newAnecdote,
        icon: const Icon(Icons.add),
        label: const Text('Anecdote'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            Card(
              margin: const EdgeInsets.all(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${l.lastName}, ${l.firstName} ${l.middleName ?? ''}'.trim(), style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text('LRN ${l.lrn}'),
                  Text('${l.sex == 'M' ? 'Male' : 'Female'} · Born ${fmt.format(DateTime.parse(l.birthdate))}'),
                  Text('${widget.section.title}'
                      '${widget.enrollmentStatus == 'active' ? '' : ' (${widget.enrollmentStatus})'}'),
                ]),
              ),
            ),
            if (_attendance != null) _AttendanceCard(_attendance!),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text('Anecdotes${anecdotes == null ? '' : ' ($_total)'}', style: theme.textTheme.titleMedium),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.all(16), child: Text(_error!)),
            if (anecdotes == null && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            if (anecdotes != null && anecdotes.isEmpty)
              const Padding(padding: EdgeInsets.all(16), child: Text('No anecdotes you can see about this student.')),
            for (final a in anecdotes ?? const <Anecdote>[])
              ListTile(
                title: Text(a.description, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text([
                  fmt.format(a.occurredAt.toLocal()),
                  if (a.finalCategory != null) categoryLabels[a.finalCategory] ?? a.finalCategory!,
                  a.isOpen ? 'Open' : 'Resolved',
                ].join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AnecdoteDetailScreen(id: a.id)));
                  _load();
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Last 90 days of attendance: counts, rate, and each absence, late and excused day.
class _AttendanceCard extends StatelessWidget {
  const _AttendanceCard(this.data);

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final c = data['counts'] as Map<String, dynamic>;
    final rate = data['rate'] as num?;
    final records = (data['records'] as List).cast<Map<String, dynamic>>();
    final streak = data['absence_streak'] as int? ?? 0;
    final alert = data['absence_streak_alert'] as int? ?? 3;
    final day = DateFormat('EEE, MMM d');
    const labels = {'absent': 'Absent', 'late': 'Late', 'excused': 'Excused'};
    return Card(
      key: const Key('attendance-card'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: ExpansionTile(
        leading: streak >= alert ? Icon(Icons.warning_amber, color: Theme.of(context).colorScheme.error) : null,
        title: Text(streak >= alert ? 'Absent $streak school days in a row' : 'Attendance (last 90 days)'),
        subtitle: Text(
          '${rate == null ? 'No roll calls yet' : '${(rate * 100).round()}% attended'}'
          ' · ${c['absent']} absent · ${c['late']} late · ${c['excused']} excused',
        ),
        children: [
          if (records.isEmpty) const ListTile(dense: true, title: Text('No absences, lates or excused days.')),
          for (final r in records)
            ListTile(
              dense: true,
              leading: Icon(
                r['status'] == 'absent'
                    ? Icons.close
                    : r['status'] == 'late'
                    ? Icons.schedule
                    : Icons.event_busy,
              ),
              title: Text('${day.format(DateTime.parse(r['date'] as String))} · ${labels[r['status']] ?? r['status']}'),
              subtitle: Text('${(r['period'] as String).replaceAll('_', ' ').toUpperCase()} · ${r['section'] ?? ''}'),
            ),
        ],
      ),
    );
  }
}
