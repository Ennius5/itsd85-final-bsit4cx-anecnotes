import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api/api_client.dart';
import '../app_scope.dart';

/// Admin: browse the audit log, newest first, filtered by action and date (US-17). Read-only.
class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key});

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  final _items = <Map<String, dynamic>>[];
  List<String> _actions = [];
  String? _action;
  DateTimeRange? _range;
  int _page = 0;
  int _lastPage = 1;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  Future<void> _reload() async {
    _items.clear();
    _page = 0;
    _lastPage = 1;
    await _more();
  }

  Future<void> _more() async {
    if (_loading || _page >= _lastPage) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final day = DateFormat('yyyy-MM-dd');
    try {
      final j = await AppScope.of(context).auth.api.get(
        '/audit-logs',
        query: {
          'page': '${_page + 1}',
          'action': ?_action,
          if (_range != null) 'from': day.format(_range!.start),
          if (_range != null) 'to': day.format(_range!.end),
        },
      );
      setState(() {
        _items.addAll([for (final e in j['data'] as List) e as Map<String, dynamic>]);
        _page = (j['meta'] as Map)['current_page'] as int;
        _lastPage = (j['meta'] as Map)['last_page'] as int;
        _actions = [for (final a in j['actions'] as List) a as String];
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
      initialDateRange: _range,
    );
    if (range == null) return;
    setState(() => _range = range);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('MMM d, yyyy h:mm a');
    final day = DateFormat('MMM d');
    return Scaffold(
      appBar: AppBar(title: const Text('Audit log')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<String?>(
                  key: const Key('audit-action'),
                  value: _action,
                  hint: const Text('All actions'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All actions')),
                    for (final a in _actions) DropdownMenuItem(value: a, child: Text(a.replaceAll('_', ' '))),
                  ],
                  onChanged: (v) {
                    setState(() => _action = v);
                    _reload();
                  },
                ),
                OutlinedButton.icon(
                  onPressed: _pickRange,
                  icon: const Icon(Icons.date_range, size: 18),
                  label: Text(
                    _range == null ? 'Any date' : '${day.format(_range!.start)} – ${day.format(_range!.end)}',
                  ),
                ),
                if (_range != null)
                  TextButton(
                    onPressed: () {
                      setState(() => _range = null);
                      _reload();
                    },
                    child: const Text('Clear dates'),
                  ),
              ],
            ),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.all(16), child: Text(_error!)),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.pixels > n.metrics.maxScrollExtent - 300) _more();
                return false;
              },
              child: ListView.builder(
                itemCount: _items.length + (_loading ? 1 : 0),
                itemBuilder: (context, i) {
                  if (i >= _items.length) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final e = _items[i];
                  final who = (e['user'] as Map?)?['name'] as String? ?? 'System';
                  final when = e['created_at'] == null
                      ? ''
                      : fmt.format(DateTime.parse(e['created_at'] as String).toLocal());
                  final changes = {
                    if (e['old_values'] != null) 'Before': e['old_values'],
                    if (e['new_values'] != null) 'After': e['new_values'],
                  };
                  return ExpansionTile(
                    key: Key('audit-${e['id']}'),
                    title: Text(
                      '${(e['action'] as String).replaceAll('_', ' ')}${e['record'] == null ? '' : ' · ${e['record']}'}',
                    ),
                    subtitle: Text('$who · $when${e['ip_address'] == null ? '' : ' · ${e['ip_address']}'}'),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    children: [
                      if (changes.isEmpty) const Text('No values recorded.'),
                      for (final MapEntry(:key, :value) in changes.entries)
                        SelectableText(
                          '$key: ${const JsonEncoder.withIndent('  ').convert(value)}',
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
