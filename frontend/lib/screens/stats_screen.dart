import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../app_scope.dart';

/// Counts by section, category and month (US-16). Advisers see only their sections; the server does the scoping.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  Map<String, dynamic>? _data;
  int? _sectionId; // null = all sections I may see
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final j = await AppScope.of(context).auth.api.get(
        '/stats',
        query: {if (_sectionId != null) 'section_id': '$_sectionId'},
      );
      setState(() => _data = j['data'] as Map<String, dynamic>);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(title: const Text('Statistics')),
      body: _error != null
          ? Center(child: Text(_error!))
          : d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _sectionPicker((d['sections'] as List).cast<Map<String, dynamic>>()),
                  _top((d['top_categories'] as List).cast<Map<String, dynamic>>()),
                  _flags(d['flags'] as Map<String, dynamic>),
                  _section('Attendance rate per section per month', 'Present and late count as attended.', [
                    for (final r in (d['attendance'] as List).cast<Map<String, dynamic>>())
                      _Bar(
                        '${r['month']} · ${r['section']}',
                        (r['rate'] as num).toDouble(),
                        '${((r['rate'] as num) * 100).round()}%  (${r['absent']} absent)',
                      ),
                  ]),
                  _anecdotes((d['anecdotes'] as List).cast<Map<String, dynamic>>()),
                ],
              ),
            ),
    );
  }

  Widget _sectionPicker(List<Map<String, dynamic>> sections) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: DropdownButtonFormField<int?>(
      key: const Key('stats-section'),
      initialValue: _sectionId,
      decoration: const InputDecoration(labelText: 'Show', border: OutlineInputBorder()),
      items: [
        const DropdownMenuItem<int?>(value: null, child: Text('All sections')),
        for (final s in sections) DropdownMenuItem<int?>(value: s['id'] as int, child: Text('${s['label']}')),
      ],
      onChanged: (v) {
        setState(() {
          _sectionId = v;
          _data = null;
        });
        _load();
      },
    ),
  );

  Widget _top(List<Map<String, dynamic>> rows) {
    final max = rows.isEmpty ? 1 : rows.first['count'] as int;
    return _section('Most common anecdote categories', 'Last 30 days, most frequent first.', [
      for (final r in rows)
        _Bar((r['category'] as String).replaceAll('_', ' '), (r['count'] as int) / max, '${r['count']}'),
    ]);
  }

  Widget _flags(Map<String, dynamic> f) {
    final open = f['pending'] as int;
    final resolved = (f['confirmed'] as int) + (f['dismissed'] as int);
    final total = open + resolved;
    return _section('Behavior flags', 'Open = pending review; resolved = confirmed or dismissed.', [
      _Bar('Open', total == 0 ? 0 : open / total, '$open'),
      _Bar(
        'Resolved',
        total == 0 ? 0 : resolved / total,
        '$resolved (${f['confirmed']} confirmed, ${f['dismissed']} dismissed)',
      ),
    ]);
  }

  Widget _anecdotes(List<Map<String, dynamic>> rows) {
    final max = rows.fold<int>(1, (m, r) => (r['count'] as int) > m ? r['count'] as int : m);
    return _section('Anecdotes per category per month', null, [
      for (final r in rows)
        _Bar(
          '${r['month']} · ${(r['category'] as String).replaceAll('_', ' ')}',
          (r['count'] as int) / max,
          '${r['count']}',
        ),
    ]);
  }

  Widget _section(String title, String? note, List<Widget> bars) => Card(
    margin: const EdgeInsets.only(bottom: 16),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (note != null) Text(note, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          if (bars.isEmpty) const Text('No data yet.') else ...bars,
        ],
      ),
    ),
  );
}

/// One labeled horizontal bar; [fraction] is 0..1.
class _Bar extends StatelessWidget {
  const _Bar(this.label, this.fraction, this.value);

  final String label;
  final double fraction;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            Text(value),
          ],
        ),
        const SizedBox(height: 4),
        LinearProgressIndicator(value: fraction, minHeight: 8, borderRadius: BorderRadius.circular(4)),
      ],
    ),
  );
}
