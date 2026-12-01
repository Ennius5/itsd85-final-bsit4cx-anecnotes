import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// How the statistics are drawn. Table keeps exact numbers (and is the accessible view).
enum ChartMode { pie, bar, line, table }

/// Validated categorical palette (8 hues, fixed order; CVD-checked). A series keeps its color whatever is shown.
const seriesColors = [
  Color(0xFF257DE0), // blue
  Color(0xFFF47230), // orange
  Color(0xFF00B894), // aqua
  Color(0xFFF2A600), // yellow
  Color(0xFFEE7FAC), // magenta
  Color(0xFF008A17), // green
  Color(0xFF6A4CE2), // violet
  Color(0xFFEC4647), // red
];
const otherColor = Color(0xFF9E9E9E);

/// Anecdote categories in the server's fixed order, so each always gets the same color.
const categoryOrder = [
  'attendance_tardiness',
  'disruptive_behavior',
  'defiance_disrespect',
  'aggression_bullying',
  'academic_concern',
  'wellbeing_concern',
  'positive_behavior',
  'other',
];

Color categoryColor(String c) {
  final i = categoryOrder.indexOf(c);
  return i < 0 ? otherColor : seriesColors[i];
}

String pretty(String key) => key.replaceAll('_', ' ');

/// One labeled value of a part-to-whole or bar chart.
class Slice {
  const Slice(this.label, this.value, this.color);
  final String label;
  final double value;
  final Color color;
}

/// One line of a trend chart: a value per month.
class Series {
  const Series(this.label, this.color, this.byMonth);
  final String label;
  final Color color;
  final Map<String, double> byMonth;
}

/// A card with a title, a chart drawn as [mode] (pie, bar or line), and a legend with the values.
class ChartCard extends StatelessWidget {
  const ChartCard({
    super.key,
    required this.title,
    this.note,
    required this.mode,
    required this.slices,
    required this.trend,
    this.percent = false,
    this.trendNote,
  });

  final String title;
  final String? note;
  final ChartMode mode;

  /// For pie and bar.
  final List<Slice> slices;

  /// For line (x = months).
  final List<Series> trend;

  /// Values are 0..1 rates: show them as percentages.
  final bool percent;
  final String? trendNote;

  String _fmt(double v) => percent ? '${(v * 100).round()}%' : '${v.round()}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final empty = mode == ChartMode.line ? trend.every((s) => s.byMonth.isEmpty) : slices.every((s) => s.value == 0);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            if ((mode == ChartMode.line ? trendNote : note) != null)
              Text((mode == ChartMode.line ? trendNote : note)!, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            if (empty)
              const Text('No data yet.')
            else ...[
              SizedBox(
                height: mode == ChartMode.bar ? 280 : 220, // room for the tilted names under the bars
                child: switch (mode) {
                  ChartMode.pie => _pie(theme),
                  ChartMode.bar => _bar(theme),
                  _ => _line(theme),
                },
              ),
              const SizedBox(height: 12),
              _legend(theme),
            ],
          ],
        ),
      ),
    );
  }

  Widget _pie(ThemeData theme) {
    final total = slices.fold<double>(0, (s, x) => s + x.value);
    return PieChart(
      PieChartData(
        sectionsSpace: 2, // surface gap between slices
        centerSpaceRadius: 0,
        pieTouchData: PieTouchData(enabled: true),
        sections: [
          for (final s in slices.where((s) => s.value > 0))
            PieChartSectionData(
              value: s.value,
              color: s.color,
              radius: 100,
              // Direct labels only on slices big enough to hold them; the legend names every slice.
              title: s.value / total >= 0.08 ? '${(s.value / total * 100).round()}%' : '',
              titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
            ),
        ],
      ),
    );
  }

  /// Each bar gets at least this much width; more bars than fit scroll sideways instead of squeezing the names.
  static const _minBarSlot = 56.0;

  Widget _bar(ThemeData theme) => LayoutBuilder(
    builder: (context, box) {
      final needed = slices.length * _minBarSlot + 48;
      final chart = _barChart(theme);
      if (needed <= box.maxWidth) return chart;
      return SingleChildScrollView(
        key: const Key('bar-scroll'),
        scrollDirection: Axis.horizontal,
        child: SizedBox(width: needed, child: chart),
      );
    },
  );

  Widget _barChart(ThemeData theme) {
    final max = slices.fold<double>(0, (m, s) => s.value > m ? s.value : m);
    return BarChart(
      BarChartData(
        maxY: percent ? 1 : (max * 1.15).ceilToDouble().clamp(1, double.infinity),
        gridData: FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => _gridLine(theme)),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, _, rod, _) => BarTooltipItem(
              '${slices[group.x].label}\n${_fmt(rod.toY)}',
              const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (v, _) => Text(_fmt(v), style: theme.textTheme.labelSmall),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 76,
              // Names are tilted so neighbors do not run together; the tooltip shows the full name.
              getTitlesWidget: (v, _) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Transform.rotate(
                  angle: -0.7,
                  alignment: Alignment.topRight,
                  child: SizedBox(
                    width: 84,
                    child: Text(
                      _short(slices[v.toInt()].label),
                      style: theme.textTheme.labelSmall,
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < slices.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: slices[i].value,
                  color: slices[i].color,
                  width: 18,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _line(ThemeData theme) {
    final months = {for (final s in trend) ...s.byMonth.keys}.toList()..sort();
    final max = trend.expand((s) => s.byMonth.values).fold<double>(0, (m, v) => v > m ? v : m);
    String monthLabel(int i) =>
        i < 0 || i >= months.length ? '' : DateFormat('MMM yy').format(DateTime.parse('${months[i]}-01'));
    return LineChart(
      LineChartData(
        minY: 0,
        maxY: percent ? 1 : (max * 1.15).ceilToDouble().clamp(1, double.infinity),
        minX: 0,
        maxX: (months.length - 1).clamp(1, 1 << 20).toDouble(),
        gridData: FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => _gridLine(theme)),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem(
                  '${trend[s.barIndex].label}: ${_fmt(s.y)}',
                  const TextStyle(color: Colors.white, fontSize: 12),
                ),
            ],
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (v, _) => Text(_fmt(v), style: theme.textTheme.labelSmall),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: 24,
              getTitlesWidget: (v, _) => Text(monthLabel(v.toInt()), style: theme.textTheme.labelSmall),
            ),
          ),
        ),
        lineBarsData: [
          for (final s in trend)
            LineChartBarData(
              spots: [
                for (var i = 0; i < months.length; i++)
                  if (s.byMonth.containsKey(months[i])) FlSpot(i.toDouble(), s.byMonth[months[i]]!),
              ],
              color: s.color,
              barWidth: 2,
              isCurved: false,
              dotData: FlDotData(
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 4,
                  color: s.color,
                  strokeWidth: 2,
                  strokeColor: theme.colorScheme.surface,
                ),
              ),
            ),
        ],
      ),
    );
  }

  FlLine _gridLine(ThemeData theme) => FlLine(color: theme.dividerColor.withValues(alpha: 0.4), strokeWidth: 1);

  /// Legend: always present for 2+ series; names and values in text colors, the swatch carries identity.
  Widget _legend(ThemeData theme) {
    final entries = mode == ChartMode.line
        ? [for (final s in trend) (s.label, s.color, null as String?)]
        : [for (final s in slices) (s.label, s.color, _fmt(s.value))];
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      children: [
        for (final (label, color, value) in entries)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
              ),
              const SizedBox(width: 6),
              Text(value == null ? label : '$label  $value', style: theme.textTheme.bodySmall),
            ],
          ),
      ],
    );
  }

  static String _short(String s) => s.length <= 16 ? s : '${s.substring(0, 15)}…';
}
