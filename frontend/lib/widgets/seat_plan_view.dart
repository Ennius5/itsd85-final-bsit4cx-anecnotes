import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/school_repository.dart';

/// The classroom as a grid of seats, front of the room at the top (US-05).
///
/// Viewing: tap a student to open them. Arranging (adviser or admin): tap a student, then a seat. Tapping an
/// occupied seat swaps the two. "Fill in order" seats everyone in SF order, row by row.
class SeatPlanView extends StatefulWidget {
  const SeatPlanView({
    super.key,
    required this.detail,
    required this.canArrange,
    required this.onOpen,
    required this.onSave,
  });

  final SectionDetail detail;
  final bool canArrange;
  final void Function(Enrollment) onOpen;

  /// Saves the plan; throws [ApiException] on failure.
  final Future<void> Function(int rows, int cols, Map<int, (int, int)> seats) onSave;

  @override
  State<SeatPlanView> createState() => _SeatPlanViewState();
}

class _SeatPlanViewState extends State<SeatPlanView> {
  bool _arranging = false;
  bool _saving = false;
  late int _rows;
  late int _cols;

  /// Enrollment id -> (row, col), 1-based.
  late Map<int, (int, int)> _seats;
  int? _selected;

  List<Enrollment> get _active => widget.detail.enrollments.where((e) => e.isActive).toList();

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(SeatPlanView old) {
    super.didUpdateWidget(old);
    if (!_arranging && old.detail != widget.detail) _reset();
  }

  void _reset() {
    _rows = widget.detail.summary.seatRows;
    _cols = widget.detail.summary.seatCols;
    _seats = {
      for (final e in _active)
        if (e.seatRow != null && e.seatCol != null) e.id: (e.seatRow!, e.seatCol!),
    };
    _selected = null;
  }

  int? _occupant(int r, int c) {
    for (final MapEntry(:key, :value) in _seats.entries) {
      if (value == (r, c)) return key;
    }
    return null;
  }

  void _tapSeat(int r, int c) {
    final occupant = _occupant(r, c);
    if (!_arranging) {
      if (occupant != null) widget.onOpen(_active.firstWhere((e) => e.id == occupant));
      return;
    }
    setState(() {
      final selected = _selected;
      if (selected == null || selected == occupant) {
        _selected = selected == occupant ? null : occupant;
        return;
      }
      final from = _seats[selected];
      _seats[selected] = (r, c);
      if (occupant != null) {
        if (from == null) {
          _seats.remove(occupant); // swapped with an unseated student
        } else {
          _seats[occupant] = from;
        }
      }
      _selected = null;
    });
  }

  void _resize(int rows, int cols) {
    if (rows < 1 || cols < 1 || rows > 12 || cols > 12) return;
    setState(() {
      _rows = rows;
      _cols = cols;
      _seats.removeWhere((_, s) => s.$1 > rows || s.$2 > cols);
    });
  }

  void _fillInOrder() {
    setState(() {
      _seats = {};
      var i = 0;
      for (final e in _active) {
        if (i >= _rows * _cols) break;
        _seats[e.id] = (i ~/ _cols + 1, i % _cols + 1);
        i++;
      }
      _selected = null;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.onSave(_rows, _cols, Map.of(_seats));
      if (mounted) setState(() => _arranging = false);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final byId = {for (final e in _active) e.id: e};
    final unseated = _active.where((e) => !_seats.containsKey(e.id)).toList();

    Widget seatCell(int r, int c, double size) {
      final id = _occupant(r, c);
      final e = id == null ? null : byId[id];
      final selected = id != null && id == _selected;
      return Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: selected
              ? scheme.primary
              : e == null
              ? Colors.transparent
              : (e.learner.sex == 'M' ? scheme.primaryContainer : scheme.tertiaryContainer),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: e == null ? scheme.outlineVariant : Colors.transparent),
          ),
          child: InkWell(
            key: Key('seat-$r-$c'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => _tapSeat(r, c),
            child: SizedBox(
              width: size,
              height: size * 0.8,
              child: Center(
                child: e == null
                    ? (_arranging && _selected != null ? Icon(Icons.add, size: 16, color: scheme.outline) : null)
                    : Padding(
                        padding: const EdgeInsets.all(2),
                        child: Text(
                          '${e.learner.lastName}\n${e.learner.firstName.split(' ').first}',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: selected ? scheme.onPrimary : null,
                            height: 1.1,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.canArrange)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _arranging
                ? Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _Stepper(label: 'Rows', value: _rows, onChanged: (v) => _resize(v, _cols)),
                      _Stepper(label: 'Columns', value: _cols, onChanged: (v) => _resize(_rows, v)),
                      OutlinedButton(
                        key: const Key('fill-seats'),
                        onPressed: _fillInOrder,
                        child: const Text('Fill in order'),
                      ),
                      TextButton(onPressed: () => setState(() => _seats.clear()), child: const Text('Clear')),
                      TextButton(
                        onPressed: () => setState(() {
                          _arranging = false;
                          _reset();
                        }),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        key: const Key('save-seats'),
                        onPressed: _saving ? null : _save,
                        child: const Text('Save'),
                      ),
                    ],
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: const Key('arrange-seats'),
                      onPressed: () => setState(() => _arranging = true),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Arrange seats'),
                    ),
                  ),
          ),
        if (_arranging)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              _selected == null
                  ? 'Tap a student, then tap a seat.'
                  : 'Now tap a seat. Tapping a taken seat swaps the two.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(6)),
          child: Text('Front of the classroom', textAlign: TextAlign.center, style: theme.textTheme.labelMedium),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final size = ((constraints.maxWidth - 32) / _cols - 4).clamp(44.0, 96.0);
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  for (var r = 1; r <= _rows; r++)
                    Row(children: [for (var c = 1; c <= _cols; c++) seatCell(r, c, size)]),
                ],
              ),
            );
          },
        ),
        if (unseated.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text('Not seated (${unseated.length})', style: theme.textTheme.titleSmall),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final e in unseated)
                  ChoiceChip(
                    key: Key('unseated-${e.id}'),
                    label: Text(e.learner.fullName),
                    selected: _selected == e.id,
                    onSelected: (_) =>
                        _arranging ? setState(() => _selected = _selected == e.id ? null : e.id) : widget.onOpen(e),
                  ),
              ],
            ),
          ),
        ],
        if (_arranging && _selected != null && _seats.containsKey(_selected))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('unseat'),
                onPressed: () => setState(() {
                  _seats.remove(_selected);
                  _selected = null;
                }),
                icon: const Icon(Icons.event_seat_outlined),
                label: Text('Remove ${byId[_selected]?.learner.fullName ?? ''} from their seat'),
              ),
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.label, required this.value, required this.onChanged});

  final String label;
  final int value;
  final void Function(int) onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        visualDensity: VisualDensity.compact,
        onPressed: () => onChanged(value - 1),
        icon: const Icon(Icons.remove),
        tooltip: 'Fewer ${label.toLowerCase()}',
      ),
      Text('$value $label'),
      IconButton(
        visualDensity: VisualDensity.compact,
        onPressed: () => onChanged(value + 1),
        icon: const Icon(Icons.add),
        tooltip: 'More ${label.toLowerCase()}',
      ),
    ],
  );
}
