import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../app_scope.dart';
import '../widgets/stats_charts.dart';

/// Counts by section, category and month (US-16). Advisers see only their sections; the server does the scoping.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  Map<String, dynamic>? _data;
  int? _sectionId; // null = all sections I may see
  ChartMode _mode = ChartMode.pie;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final j = await AppScope.of(context).auth.api
          .get('/stats', query: {if (_sectionId != null) 'section_id': '$_sectionId'});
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
                  _modePicker(),
                  if (_mode != ChartMode.table)
                    ..._charts(d)
                  else ...[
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
                ],
              ),
            ),
    );
  }

  Widget _modePicker() => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: SegmentedButton<ChartMode>(
      key: const Key('chart-mode'),
      segments: const [
        ButtonSegment(value: ChartMode.pie, icon: Icon(Icons.pie_chart_outline), label: Text('Pie')),
        ButtonSegment(value: ChartMode.bar, icon: Icon(Icons.bar_chart), label: Text('Bar')),
        ButtonSegment(value: ChartMode.line, icon: Icon(Icons.show_chart), label: Text('Line')),
        ButtonSegment(value: ChartMode.table, icon: Icon(Icons.table_rows_outlined), label: Text('Table')),
      ],
      selected: {_mode},
      showSelectedIcon: false,
      onSelectionChanged: (v) => setState(() => _mode = v.first),
    ),
  );

  /// The three charts: anecdote categories, attendance, behavior flags.
  List<Widget> _charts(Map<String, dynamic> d) {
    List<Map<String, dynamic>> rows(String key) => (d[key] as List? ?? const []).cast<Map<String, dynamic>>();

    // Anecdote categories: share in the last 30 days; trend per month.
    final top = rows('top_categories');
    final perMonth = <String, Map<String, double>>{};
    for (final r in rows('anecdotes')) {
      (perMonth[r['category'] as String] ??= {})[r['month'] as String] = (r['count'] as num).toDouble();
    }
    final categories = perMonth.keys.toList()
      ..sort((a, b) => categoryOrder.indexOf(a).compareTo(categoryOrder.indexOf(b)));

    // Attendance: all marks by status; rate per section; rate per month per section.
    final att = rows('attendance');
    const statuses = ['present', 'late', 'absent', 'excused'];
    const statusColors = [Color(0xFF257DE0), Color(0xFFF2A600), Color(0xFFEC4647), Color(0xFF6A4CE2)];
    final totals = {for (final st in statuses) st: att.fold<double>(0, (t, r) => t + (r[st] as num).toDouble())};
    final bySection = <String, List<double>>{}; // section -> [attended, all]
    final rateTrend = <String, Map<String, double>>{};
    for (final r in att) {
      final section = '${r['section']}';
      final attended = (r['present'] as num) + (r['late'] as num);
      final all = statuses.fold<num>(0, (t, st) => t + (r[st] as num));
      final acc = bySection[section] ??= [0, 0];
      acc[0] += attended;
      acc[1] += all;
      (rateTrend[section] ??= {})[r['month'] as String] = (r['rate'] as num).toDouble();
    }
    final sections = bySection.keys.toList()..sort();

    // Flags: open vs resolved; raised per month.
    final f = d['flags'] as Map<String, dynamic>;

    return [
      ChartCard(
        title: 'Anecdote categories',
        note: 'Last 30 days, by the human correction or else the AI category.',
        trendNote: 'Anecdotes per month, by category.',
        mode: _mode,
        slices: [
          for (final r in top)
            Slice(
              pretty(r['category'] as String),
              (r['count'] as num).toDouble(),
              categoryColor(r['category'] as String),
            ),
        ],
        trend: [for (final c in categories) Series(pretty(c), categoryColor(c), perMonth[c]!)],
      ),
      ChartCard(
        title: 'Attendance',
        note: _mode == ChartMode.bar
            ? 'Attendance rate per section (present and late count as attended).'
            : 'All marks by status.',
        trendNote: 'Attendance rate per month, by section.',
        percent: _mode != ChartMode.pie,
        mode: _mode,
        slices: _mode == ChartMode.bar
            ? [
                for (final sec in sections)
                  Slice(sec, bySection[sec]![1] == 0 ? 0 : bySection[sec]![0] / bySection[sec]![1], seriesColors[0]),
              ]
            : [
                for (var i = 0; i < statuses.length; i++)
                  Slice(pretty(statuses[i]), totals[statuses[i]]!, statusColors[i]),
              ],
        trend: [
          for (var i = 0; i < sections.length && i < seriesColors.length; i++)
            Series(sections[i], seriesColors[i], rateTrend[sections[i]]!),
        ],
      ),
      ChartCard(
        title: 'Behavior flags',
        note: 'Open = waiting for review; confirmed and dismissed are resolved.',
        trendNote: 'Flags raised per month.',
        mode: _mode,
        slices: [
          Slice('open', (f['pending'] as num).toDouble(), seriesColors[1]),
          Slice('confirmed', (f['confirmed'] as num).toDouble(), seriesColors[0]),
          Slice('dismissed', (f['dismissed'] as num).toDouble(), seriesColors[2]),
        ],
        trend: [
          Series('raised', seriesColors[1], {
            for (final r in rows('flags_by_month')) r['month'] as String: (r['raised'] as num).toDouble(),
          }),
        ],
      ),
    ];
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
