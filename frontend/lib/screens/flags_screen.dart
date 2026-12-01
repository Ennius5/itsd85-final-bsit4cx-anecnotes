import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api/api_client.dart';
import '../app_scope.dart';
import '../models/models.dart';
import '../widgets/account_menu.dart';
import 'anecdote_detail_screen.dart';

const _triggerLabels = {
  'count_rule': 'Repeated behavior',
  'high_severity': 'High severity',
  'consecutive_absence': 'Consecutive absences',
};

/// The flag's category, or "Attendance" for an absence flag (not an anecdote category).
String _categoryLabel(Map f) =>
    f['trigger'] == 'consecutive_absence' ? 'Attendance' : categoryLabels[f['category']] ?? '${f['category']}';

/// What the flag is based on: anecdotes, or school days absent in a row.
String _basis(Map f) => f['trigger'] == 'consecutive_absence'
    ? 'Absent ${f['anecdote_count']} school days in a row'
    : '${f['anecdote_count']} anecdote(s)';

/// Guidance and admin: behavior flags to review (US-14).
class FlagListScreen extends StatefulWidget {
  const FlagListScreen({super.key});

  @override
  State<FlagListScreen> createState() => _FlagListScreenState();
}

class _FlagListScreenState extends State<FlagListScreen> {
  String _status = 'pending';
  List<Map<String, dynamic>>? _flags;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final j = await AppScope.of(context).auth.api.get('/behavior-flags', query: {'status': _status});
      if (mounted) setState(() => _flags = [for (final f in j['data'] as List) f as Map<String, dynamic>]);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final flags = _flags;
    return Scaffold(
      appBar: AppBar(title: const Text('Behavior flags'), actions: const [AccountMenu()]),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'pending', label: Text('To review')),
                ButtonSegment(value: 'confirmed', label: Text('Confirmed')),
                ButtonSegment(value: 'dismissed', label: Text('Dismissed')),
              ],
              selected: {_status},
              onSelectionChanged: (v) {
                setState(() {
                  _status = v.first;
                  _flags = null;
                });
                _load();
              },
            ),
          ),
          Expanded(
            child: _error != null
                ? Center(child: Text(_error!))
                : flags == null
                ? const Center(child: CircularProgressIndicator())
                : flags.isEmpty
                ? const Center(child: Text('No flags here.'))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      children: [
                        for (final f in flags)
                          ListTile(
                            key: Key('flag-${f['id']}'),
                            leading: Icon(
                              switch (f['trigger']) {
                                'high_severity' => Icons.priority_high,
                                'consecutive_absence' => Icons.event_busy,
                                _ => Icons.repeat,
                              },
                              color: f['trigger'] == 'high_severity' ? Theme.of(context).colorScheme.error : null,
                            ),
                            title: Text(
                              '${(f['student'] as Map)['last_name']}, ${(f['student'] as Map)['first_name']}',
                            ),
                            subtitle: Text(
                              [
                                _categoryLabel(f),
                                _triggerLabels[f['trigger']] ?? f['trigger'],
                                '${f['anecdote_count']} anecdote(s)',
                                if ((f['student'] as Map)['section'] != null) (f['student'] as Map)['section'],
                              ].join(' · '),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () async {
                              await Navigator.of(context)
                                  .push(MaterialPageRoute(builder: (_) => FlagDetailScreen(id: f['id'] as int)));
                              _load();
                            },
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// One flag: the AI summary with its sources, the anecdotes, and confirm or dismiss (US-14, US-15).
class FlagDetailScreen extends StatefulWidget {
  const FlagDetailScreen({super.key, required this.id});

  final int id;

  @override
  State<FlagDetailScreen> createState() => _FlagDetailScreenState();
}

class _FlagDetailScreenState extends State<FlagDetailScreen> {
  Map<String, dynamic>? _flag;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final j = await AppScope.of(context).auth.api.get('/behavior-flags/${widget.id}');
      if (mounted) setState(() => _flag = j['data'] as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _review(String status) async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(status == 'confirmed' ? 'Confirm this flag' : 'Dismiss this flag'),
        content: TextField(
          key: const Key('review-note'),
          controller: note,
          maxLines: 3,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'What you did or why (required)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('review-ok'),
            onPressed: () {
              if (note.text.trim().length >= 3) Navigator.of(c).pop(true);
            },
            child: Text(status == 'confirmed' ? 'Confirm' : 'Dismiss'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppScope.of(context).auth.api
          .patch('/behavior-flags/${widget.id}', {'status': status, 'review_note': note.text.trim()});
      messenger.showSnackBar(SnackBar(content: Text(status == 'confirmed' ? 'Flag confirmed.' : 'Flag dismissed.')));
      _load();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _flag;
    final theme = Theme.of(context);
    if (f == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!)),
      );
    }
    final student = f['student'] as Map;
    final anecdotes = [for (final a in f['anecdotes'] as List) a as Map<String, dynamic>];
    final summary = f['summary'] as Map?;
    final fmt = DateFormat('MMM d, yyyy');

    return Scaffold(
      appBar: AppBar(title: Text('${student['last_name']}, ${student['first_name']}')),
      bottomNavigationBar: f['status'] == 'pending'
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        key: const Key('dismiss-flag'),
                        onPressed: () => _review('dismissed'),
                        child: const Text('Dismiss'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        key: const Key('confirm-flag'),
                        onPressed: () => _review('confirmed'),
                        child: const Text('Confirm'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${_categoryLabel(f)} · ${_triggerLabels[f['trigger']] ?? f['trigger']}',
            style: theme.textTheme.titleMedium,
          ),
          Text(
            '${_basis(f)}, ${fmt.format(DateTime.parse(f['window_start'] as String))} – '
            '${fmt.format(DateTime.parse(f['window_end'] as String))}${student['section'] == null ? '' : ' · ${student['section']}'}',
          ),
          if (f['status'] != 'pending')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${f['status'] == 'confirmed' ? 'Confirmed' : 'Dismissed'}'
                '${f['reviewed_by'] == null ? '' : ' by ${(f['reviewed_by'] as Map)['name']}'}: ${f['review_note'] ?? ''}',
              ),
            ),
          const SizedBox(height: 12),
          Card(
            color: theme.colorScheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          summary == null ? 'AI summary unavailable' : summary['label'] as String,
                          style: theme.textTheme.labelLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (summary == null)
                    const Text('The AI could not summarize these records right now. Read the anecdotes below.')
                  else
                    for (final s in summary['sentences'] as List)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('${(s as Map)['text']}  [${(s['sources'] as List).join(', ')}]'),
                      ),
                  if (summary != null)
                    Text('${summary['provider']} · ${summary['model']}', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('Anecdotes', style: theme.textTheme.titleMedium),
          for (final (i, a) in anecdotes.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(radius: 14, child: Text('${i + 1}')),
              title: Text(a['description'] as String, maxLines: 3, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                '${fmt.format(DateTime.parse(a['occurred_at'] as String).toLocal())} · ${a['location'] ?? ''} · ${a['author'] ?? ''}',
              ),
              onTap: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => AnecdoteDetailScreen(id: a['id'] as String))),
            ),
        ],
      ),
    );
  }
}
