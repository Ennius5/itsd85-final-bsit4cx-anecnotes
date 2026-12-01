import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/api_client.dart';
import '../api/school_repository.dart';
import '../app_scope.dart';
import '../widgets/seat_plan_view.dart';
import 'roll_call_screen.dart';
import 'section_form_dialog.dart';
import 'student_form_screen.dart';
import 'student_screen.dart';

/// One section's students, males first then females, as on SF2 (US-06).
class SectionDetailScreen extends StatefulWidget {
  const SectionDetailScreen({super.key, required this.sectionId, required this.title});

  final int sectionId;
  final String title;

  @override
  State<SectionDetailScreen> createState() => _SectionDetailScreenState();
}

class _SectionDetailScreenState extends State<SectionDetailScreen> {
  SectionDetail? _detail;
  String? _error;
  String _query = '';
  bool _seatView = false;

  SchoolRepository get _repo => SchoolRepository(AppScope.of(context).auth.api);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final detail = await _repo.section(widget.sectionId);
      if (mounted) setState(() => _detail = detail);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _menu(String action) async {
    final detail = _detail!;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    switch (action) {
      case 'edit':
        final saved = await showDialog<SectionSummary>(
          context: context,
          builder: (_) => SectionFormDialog(existing: detail.summary),
        );
        if (saved != null) _load();
      case 'add':
        final added = await navigator.push<bool>(
          MaterialPageRoute(builder: (_) => StudentFormScreen(section: detail.summary)),
        );
        if (added == true) {
          messenger.showSnackBar(const SnackBar(content: Text('Student added.')));
          _load();
        }
      case 'delete':
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('Delete ${detail.summary.title}?'),
            content: const Text('The section is hidden. Students, attendance and anecdotes are kept.'),
            actions: [
              TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Delete')),
            ],
          ),
        );
        if (ok != true) return;
        try {
          await _repo.deleteSection(detail.summary.id);
          messenger.showSnackBar(const SnackBar(content: Text('Section deleted.')));
          navigator.pop();
        } on ApiException catch (e) {
          messenger.showSnackBar(SnackBar(content: Text(e.message)));
        }
    }
  }

  Future<void> _openStudent(Enrollment e) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StudentScreen(learner: e.learner, section: _detail!.summary, enrollmentStatus: e.status),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).auth.user!;
    final detail = _detail;
    return Scaffold(
      appBar: AppBar(
        title: Text(detail?.summary.title ?? widget.title),
        actions: [
          if (detail != null && _canArrange)
            IconButton(
              key: const Key('export-sf2'),
              tooltip: 'Export SF2',
              icon: const Icon(Icons.download_outlined),
              onPressed: () => _exportSf2(detail.summary),
            ),
          if (user.isAdmin && detail != null)
            PopupMenuButton<String>(
              key: const Key('section-menu'),
              onSelected: _menu,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit section / adviser')),
                PopupMenuItem(value: 'add', child: Text('Add student')),
                PopupMenuItem(value: 'delete', child: Text('Delete section')),
              ],
            ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  TextButton(onPressed: _load, child: const Text('Try again')),
                ],
              ),
            )
          : detail == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _list(detail)),
    );
  }

  Widget _list(SectionDetail detail) {
    final theme = Theme.of(context);
    final q = _query.toLowerCase();
    bool matches(Enrollment e) =>
        q.isEmpty || e.learner.fullName.toLowerCase().contains(q) || e.learner.lrn.startsWith(q);
    final active = detail.enrollments.where((e) => e.isActive && matches(e)).toList();
    final males = active.where((e) => e.learner.sex == 'M').toList();
    final females = active.where((e) => e.learner.sex == 'F').toList();
    final inactive = detail.enrollments.where((e) => !e.isActive && matches(e)).toList();
    final s = detail.summary;

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(text, style: theme.textTheme.titleSmall),
    );
    Widget tile(Enrollment e, int? number) => ListTile(
      key: Key('student-${e.learner.id}'),
      leading: number == null
          ? const Icon(Icons.person_off_outlined)
          : CircleAvatar(radius: 16, child: Text('$number')),
      title: Text(e.learner.fullName),
      subtitle: Text(
        e.isActive
            ? 'LRN ${e.learner.lrn}'
            : '${e.status[0].toUpperCase()}${e.status.substring(1)} · LRN ${e.learner.lrn}',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _openStudent(e),
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            '${s.adviserName == null ? 'No adviser' : 'Adviser: ${s.adviserName}'} · School year ${s.schoolYear ?? '-'}\n'
            '${s.studentCount} students (${detail.enrollments.where((e) => e.isActive && e.learner.sex == 'M').length} male, '
            '${detail.enrollments.where((e) => e.isActive && e.learner.sex == 'F').length} female)',
          ),
        ),
        if (active.isNotEmpty || detail.enrollments.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                key: const Key('open-attendance'),
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => RollCallScreen(detail: detail)));
                },
                icon: const Icon(Icons.fact_check_outlined),
                label: Text(_canArrange ? 'Take attendance' : 'View attendance'),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SegmentedButton<bool>(
            key: const Key('view-switch'),
            segments: const [
              ButtonSegment(value: false, icon: Icon(Icons.list), label: Text('List')),
              ButtonSegment(value: true, icon: Icon(Icons.grid_view), label: Text('Seat plan')),
            ],
            selected: {_seatView},
            onSelectionChanged: (v) => setState(() => _seatView = v.first),
          ),
        ),
        if (_seatView)
          SeatPlanView(
            detail: detail,
            canArrange: _canArrange,
            onOpen: _openStudent,
            onSave: (rows, cols, seats) async {
              await _repo.saveSeatPlan(s.id, rows: rows, cols: cols, seats: seats);
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Seat plan saved.')));
              await _load();
            },
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              key: const Key('roster-search'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Find a student by name or LRN',
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
          if (detail.enrollments.isEmpty)
            const Padding(padding: EdgeInsets.all(24), child: Text('No students in this section yet.')),
          if (males.isNotEmpty) header('Male (${males.length})'),
          for (final (i, e) in males.indexed) tile(e, i + 1),
          if (females.isNotEmpty) header('Female (${females.length})'),
          for (final (i, e) in females.indexed) tile(e, i + 1),
          if (inactive.isNotEmpty) header('No longer in this section (${inactive.length})'),
          for (final e in inactive) tile(e, null),
        ],
      ],
    );
  }

  /// Asks for a month, then opens the SF2 download in the browser (US-09).
  Future<void> _exportSf2(SectionSummary s) async {
    final now = DateTime.now();
    final months = [for (var i = 0; i < 12; i++) DateTime(now.year, now.month - i)];
    final month = await showDialog<DateTime>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Export SF2 for which month?'),
        children: [
          for (final m in months)
            SimpleDialogOption(
              key: Key('sf2-${DateFormat('yyyy-MM').format(m)}'),
              onPressed: () => Navigator.of(c).pop(m),
              child: Text(DateFormat('MMMM yyyy').format(m)),
            ),
        ],
      ),
    );
    if (month == null || !mounted) return;
    final warning = AppScope.of(context).sync?.exportWarning();
    if (warning != null) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Not everything has synced'),
          content: Text(warning),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Export anyway')),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      final link = await _repo.sf2Link(s.id, DateFormat('yyyy-MM').format(month));
      if (!await openExternalUrl(link)) {
        messenger.showSnackBar(const SnackBar(content: Text('Could not open the download.')));
      }
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  bool get _canArrange {
    final user = AppScope.of(context).auth.user!;
    return user.isAdmin || _detail?.summary.adviserId == user.id;
  }
}

/// Opens a link in the browser, which downloads the file (web and Android). Tests replace it.
Future<bool> Function(Uri) openExternalUrl = (url) => launchUrl(url, mode: LaunchMode.externalApplication);
