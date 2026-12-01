import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api/api_client.dart';
import 'offline_sync.dart';

/// Records from this phone that the server held back because they changed there since (sync conflicts).
/// For each, the user keeps the server's version (the default), uses the phone's, or for anecdote edits picks per
/// field, like resolving a merge conflict. Choosing the phone's version is sent with `force`; the server still
/// checks permissions and the 15-minute window, and logs the override.
class ConflictScreen extends StatelessWidget {
  const ConflictScreen({super.key, required this.sync});

  final OfflineSync sync;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sync conflicts')),
    body: ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        if (sync.conflicts.isEmpty) {
          return const Center(child: Text('No conflicts. Everything on this phone matches the server.'));
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'These changes from this phone were made before newer changes on the server. '
                'The server version is kept unless you choose otherwise.',
              ),
            ),
            for (var i = 0; i < sync.conflicts.length; i++)
              _ConflictCard(key: ValueKey(sync.conflicts[i]['item']), sync: sync, index: i),
          ],
        );
      },
    ),
  );
}

const _fieldLabels = {
  'description': 'What happened',
  'location': 'Location',
  'action_taken': 'Action taken',
  'occurred_at': 'Date and time',
  'category_override': 'Category',
  'severity_override': 'Severity',
  'status': 'Status',
  'resolution_note': 'Resolution note',
};

class _ConflictCard extends StatefulWidget {
  const _ConflictCard({super.key, required this.sync, required this.index});

  final OfflineSync sync;
  final int index;

  @override
  State<_ConflictCard> createState() => _ConflictCardState();
}

class _ConflictCardState extends State<_ConflictCard> {
  /// Per-field pick for anecdote edits: true = phone.
  final _usePhone = <String, bool>{};
  bool _busy = false;
  String? _error;

  Map<String, dynamic> get _conflict => widget.sync.conflicts[widget.index];
  Map<String, dynamic> get _item => _conflict['item'] as Map<String, dynamic>;
  Map<String, dynamic> get _body => _item['body'] as Map<String, dynamic>;
  Map<String, dynamic> get _server => (_conflict['server'] as Map<String, dynamic>?) ?? const {};
  String get _path => _item['path'] as String;
  bool get _isRollCall => _path == '/attendance-sessions';
  bool get _isResolve => _path.endsWith('/resolve');

  /// Rows that differ: field -> (server, phone).
  Map<String, (String, String)> get _rows {
    String show(Object? v) => v == null || '$v'.isEmpty ? '—' : '$v'.replaceAll('_', ' ');
    if (_isRollCall) {
      final server = {
        for (final r in (_server['records'] as List? ?? const []).cast<Map<String, dynamic>>())
          r['enrollment_id'] as int: r['status'] as String,
      };
      return {
        for (final r in (_body['records'] as List).cast<Map<String, dynamic>>())
          if (server[r['enrollment_id']] != r['status'])
            _studentName(r['enrollment_id'] as int): (show(server[r['enrollment_id']]), show(r['status'])),
      };
    }
    final phone = _isResolve ? {'status': 'resolved', 'resolution_note': _body['resolution_note']} : _body;
    return {
      for (final f in _fieldLabels.keys)
        if (phone.containsKey(f) && '${_server[f]}' != '${phone[f]}') f: (show(_server[f]), show(phone[f])),
    };
  }

  String _studentName(int enrollmentId) {
    final section = widget.sync.cached('/sections/${_body['section_id']}')?['data'] as Map<String, dynamic>?;
    for (final e in (section?['enrollments'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      if (e['id'] == enrollmentId) {
        final s = e['student'] as Map<String, dynamic>;
        return '${s['last_name']}, ${s['first_name']}';
      }
    }
    return 'Student #$enrollmentId';
  }

  Future<void> _decide({required bool keepServer, bool perField = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      Map<String, dynamic>? body;
      if (perField) {
        // Unticked fields are sent with the server's value, so only the ticked ones change.
        body = Map.of(_body);
        for (final f in _rows.keys.where((f) => !(_usePhone[f] ?? false))) {
          body[f] = _server[f];
        }
      }
      await widget.sync.resolveConflict(widget.index, keepServer: keepServer, body: body);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = _rows;
    final when = DateTime.tryParse(_item['queued_at'] as String? ?? '')?.toLocal();
    final title = _isRollCall
        ? 'Roll call · ${_body['session_date']} · ${'${_body['period']}'.toUpperCase().replaceAll('_', ' ')}'
        : 'Anecdote · ${(_server['student'] as Map?)?['name'] ?? ''}${_isResolve ? ' · resolving' : ''}';
    final canPickFields = !_isRollCall && !_isResolve && rows.length > 1;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            if (when != null)
              Text('Changed on this phone ${DateFormat('MMM d, h:mm a').format(when)}', style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Table(
              columnWidths: {
                0: const FlexColumnWidth(1.1),
                1: const FlexColumnWidth(1.4),
                2: const FlexColumnWidth(1.4),
                if (canPickFields) 3: const IntrinsicColumnWidth(),
              },
              border: TableBorder.all(color: theme.dividerColor),
              children: [
                TableRow(
                  decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest),
                  children: [
                    const _Cell(''),
                    const _Cell('Server (newer)', bold: true),
                    const _Cell('This phone', bold: true),
                    if (canPickFields) const _Cell('Use phone', bold: true),
                  ],
                ),
                for (final MapEntry(key: field, value: (server, phone)) in rows.entries)
                  TableRow(
                    children: [
                      _Cell(_fieldLabels[field] ?? field, bold: true),
                      _Cell(server),
                      _Cell(phone, highlight: true),
                      if (canPickFields)
                        Checkbox(
                          key: Key('pick-$field'),
                          value: _usePhone[field] ?? false,
                          onChanged: (v) => setState(() => _usePhone[field] = v ?? false),
                        ),
                    ],
                  ),
              ],
            ),
            if (rows.isEmpty) const Text('No differences remain; keeping the server version is safe.'),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton(
                  key: const Key('keep-server'),
                  onPressed: _busy ? null : () => _decide(keepServer: true),
                  child: const Text('Keep server version'),
                ),
                OutlinedButton(
                  key: const Key('use-phone'),
                  onPressed: _busy ? null : () => _decide(keepServer: false),
                  child: const Text('Use phone version'),
                ),
                if (canPickFields)
                  OutlinedButton(
                    key: const Key('apply-picks'),
                    onPressed: _busy ? null : () => _decide(keepServer: false, perField: true),
                    child: const Text('Apply my picks'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {this.bold = false, this.highlight = false});

  final String text;
  final bool bold;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Container(
    color: highlight ? Colors.amber.withValues(alpha: 0.15) : null,
    padding: const EdgeInsets.all(6),
    child: Text(text, style: TextStyle(fontWeight: bold ? FontWeight.w600 : null, fontSize: 13)),
  );
}
