import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/school_repository.dart';
import '../app_scope.dart';
import '../widgets/account_menu.dart';
import 'section_detail_screen.dart';
import 'section_form_dialog.dart';

/// Sections the user may open: all for admin and guidance, advised ones for teachers (US-06).
class SectionListScreen extends StatefulWidget {
  const SectionListScreen({super.key});

  @override
  State<SectionListScreen> createState() => _SectionListScreenState();
}

class _SectionListScreenState extends State<SectionListScreen> {
  List<SectionSummary>? _sections;
  String? _error;

  SchoolRepository get _repo => SchoolRepository(AppScope.of(context).auth.api);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final sections = await _repo.sections();
      if (mounted) setState(() => _sections = sections);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open(SectionSummary s) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SectionDetailScreen(sectionId: s.id, title: s.title)));
    _load(); // counts or names may have changed
  }

  Future<void> _create() async {
    final saved = await showDialog<SectionSummary>(context: context, builder: (_) => const SectionFormDialog());
    if (saved != null) _load();
  }

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).auth.user!;
    final sections = _sections;

    Widget body;
    if (_error != null) {
      body = _Message(text: _error!, action: TextButton(onPressed: _load, child: const Text('Try again')));
    } else if (sections == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (sections.isEmpty) {
      body = _Message(
        text: user.isAdmin
            ? 'No sections yet. Import an SF1 class list from the account menu, or add a section.'
            : 'You are not the adviser of any section this school year. You can still write anecdotes about any student from the Anecdotes tab.',
      );
    } else {
      final byGrade = <int, List<SectionSummary>>{};
      for (final s in sections) {
        byGrade.putIfAbsent(s.gradeLevel, () => []).add(s);
      }
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            for (final entry in byGrade.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text('Grade ${entry.key}', style: Theme.of(context).textTheme.titleSmall),
              ),
              for (final s in entry.value)
                ListTile(
                  key: Key('section-${s.id}'),
                  leading: CircleAvatar(child: Text('${s.gradeLevel}')),
                  title: Text(s.name),
                  subtitle: Text(
                    '${s.studentCount} students · ${s.adviserName == null ? 'No adviser' : 'Adviser: ${s.adviserName}'}'
                    '${s.adviserId == user.id ? ' (you)' : ''}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(s),
                ),
            ],
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(sections != null && sections.isNotEmpty && sections.first.schoolYear != null
            ? 'Sections · ${sections.first.schoolYear}'
            : 'Sections'),
        actions: const [AccountMenu()],
      ),
      floatingActionButton: user.isAdmin
          ? FloatingActionButton.extended(
              key: const Key('new-section'),
              heroTag: 'fab-sections',
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('Section'),
            )
          : null,
      body: body,
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center),
            ?action,
          ]),
        ),
      );
}
