import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api/api_client.dart';
import '../api/attendance_repository.dart';
import '../api/school_repository.dart';
import '../app_scope.dart';

/// Roll call on the seat plan (US-07) with the 15-minute correction window (US-08).
///
/// Everyone starts as present; tapping a student cycles present → absent → late → excused.
class RollCallScreen extends StatefulWidget {
  const RollCallScreen({super.key, required this.detail});

  final SectionDetail detail;

  @override
  State<RollCallScreen> createState() => _RollCallScreenState();
}

class _RollCallScreenState extends State<RollCallScreen> {
  DateTime _date = DateTime.now();
  String _period = 'whole_day';
  Map<String, RollCall> _saved = {};
  Map<int, String> _statuses = {};
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  String? _error;

  AttendanceRepository get _repo => AttendanceRepository(AppScope.of(context).auth.api);
  List<Enrollment> get _active => widget.detail.enrollments.where((e) => e.isActive).toList();
  RollCall? get _existing => _saved[_period];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final saved = await _repo.forDate(widget.detail.summary.id, _date);
      if (!mounted) return;
      setState(() {
        _saved = saved;
        _resetStatuses();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _resetStatuses() {
    final existing = _existing;
    _statuses = {for (final e in _active) e.id: existing?.statuses[e.id] ?? 'present'};
    _dirty = false;
  }

  bool get _canTake {
    final user = AppScope.of(context).auth.user!;
    return user.isAdmin || widget.detail.summary.adviserId == user.id;
  }

  /// Whether this user may change the roll call shown now.
  bool get _editable {
    if (!_canTake) return false;
    final existing = _existing;
    return existing == null || existing.windowOpen || AppScope.of(context).auth.user!.isAdmin;
  }

  void _cycle(Enrollment e) {
    if (!_editable) return;
    final next =
        attendanceStatuses[(attendanceStatuses.indexOf(_statuses[e.id] ?? 'present') + 1) % attendanceStatuses.length];
    setState(() {
      _statuses[e.id] = next;
      _dirty = true;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
    );
    if (picked == null || picked == _date) return;
    setState(() => _date = picked);
    await _load();
  }

  Future<void> _save() async {
    final existing = _existing;
    final messenger = ScaffoldMessenger.of(context);
    String? reason;
    if (existing != null && !existing.windowOpen) {
      reason = await _askReason();
      if (reason == null || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      final saved = await _repo.save(
        sectionId: widget.detail.summary.id,
        date: _date,
        period: _period,
        statuses: Map.of(_statuses),
        existing: existing,
        reason: reason,
      );
      if (!mounted) return;
      setState(() {
        _saved = {..._saved, _period: saved};
        _dirty = false;
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            saved.windowOpen
                ? 'Attendance saved. You can correct it until ${DateFormat.jm().format(saved.editWindowEndsAt.toLocal())}.'
                : 'Attendance saved.',
          ),
        ),
      );
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.fieldError('reason') ?? e.message)));
      if (e.statusCode == 403) _load(); // the window closed meanwhile
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<String?> _askReason() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reason for the change'),
        content: TextField(
          key: const Key('attendance-reason'),
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'e.g. Medical certificate shown by the parent'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(), child: const Text('Cancel')),
          FilledButton(
            key: const Key('reason-ok'),
            onPressed: () {
              if (controller.text.trim().isNotEmpty) Navigator.of(c).pop(controller.text.trim());
            },
            child: const Text('Save change'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.detail.summary;
    final existing = _existing;
    final counts = {for (final k in attendanceStatuses) k: _statuses.values.where((v) => v == k).length};

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Leave without saving?'),
            content: const Text('The marks you changed will be lost.'),
            actions: [
              TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Stay')),
              FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Leave')),
            ],
          ),
        );
        if (leave == true && context.mounted) {
          setState(() => _dirty = false);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text('Attendance · ${s.label}')),
        bottomNavigationBar: _editable
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton.icon(
                    key: const Key('save-attendance'),
                    onPressed: _saving || _loading || _active.isEmpty || (existing != null && !_dirty) ? null : _save,
                    icon: const Icon(Icons.check),
                    label: Text(existing == null ? 'Save attendance' : 'Save changes'),
                  ),
                ),
              )
            : null,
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
            : ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('attendance-date'),
                          onPressed: _pickDate,
                          icon: const Icon(Icons.calendar_today, size: 18),
                          label: Text(DateFormat('EEE, MMM d').format(_date)),
                        ),
                        SegmentedButton<String>(
                          key: const Key('attendance-period'),
                          showSelectedIcon: false,
                          segments: [
                            for (final p in ['whole_day', 'am', 'pm'])
                              ButtonSegment(value: p, label: Text(periodLabels[p]!)),
                          ],
                          selected: {_period},
                          onSelectionChanged: (v) => setState(() {
                            _period = v.first;
                            _resetStatuses();
                          }),
                        ),
                      ],
                    ),
                  ),
                  if (_loading) const LinearProgressIndicator(),
                  _StatusBanner(
                    existing: existing,
                    canTake: _canTake,
                    isAdmin: AppScope.of(context).auth.user!.isAdmin,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final k in attendanceStatuses)
                          Chip(
                            avatar: CircleAvatar(backgroundColor: _color(k, theme), radius: 8),
                            label: Text('${attendanceLabels[k]} ${counts[k]}', key: Key('count-$k')),
                          ),
                      ],
                    ),
                  ),
                  if (_editable)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Text(
                        'Everyone starts as present. Tap a student to change: present → absent → late → excused.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ..._grid(theme),
                ],
              ),
      ),
    );
  }

  List<Widget> _grid(ThemeData theme) {
    final s = widget.detail.summary;
    final active = _active;
    final bySeat = {
      for (final e in active)
        if (e.seatRow != null && e.seatCol != null && e.seatRow! <= s.seatRows && e.seatCol! <= s.seatCols)
          (e.seatRow!, e.seatCol!): e,
    };
    final unseated = active.where((e) => !bySeat.containsValue(e)).toList();

    Widget cell(int r, int c, double size) {
      final e = bySeat[(r, c)];
      final status = e == null ? null : _statuses[e.id] ?? 'present';
      return Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: status == null ? Colors.transparent : _color(status, theme),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: e == null ? theme.colorScheme.outlineVariant : Colors.transparent),
          ),
          child: InkWell(
            key: e == null ? null : Key('mark-${e.id}'),
            borderRadius: BorderRadius.circular(8),
            onTap: e == null ? null : () => _cycle(e),
            child: SizedBox(
              width: size,
              height: (size * 0.85).clamp(48.0, 96.0),
              child: e == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.all(2),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              e.learner.lastName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall,
                            ),
                            Text(
                              attendanceLabels[status]!,
                              style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ),
      );
    }

    return [
      if (bySeat.isNotEmpty) ...[
        Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text('Front of the classroom', textAlign: TextAlign.center, style: theme.textTheme.labelMedium),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final size = ((constraints.maxWidth - 32) / s.seatCols - 4).clamp(48.0, 96.0);
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  for (var r = 1; r <= s.seatRows; r++)
                    Row(children: [for (var c = 1; c <= s.seatCols; c++) cell(r, c, size)]),
                ],
              ),
            );
          },
        ),
      ],
      if (unseated.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            bySeat.isEmpty ? 'Students (no seat plan yet)' : 'Not seated (${unseated.length})',
            style: theme.textTheme.titleSmall,
          ),
        ),
      for (final e in unseated)
        ListTile(
          key: Key('mark-${e.id}'),
          dense: true,
          title: Text(e.learner.fullName),
          trailing: Chip(
            label: Text(attendanceLabels[_statuses[e.id] ?? 'present']!),
            backgroundColor: _color(_statuses[e.id] ?? 'present', theme),
          ),
          onTap: () => _cycle(e),
        ),
    ];
  }

  Color _color(String status, ThemeData theme) => switch (status) {
    'absent' => theme.colorScheme.errorContainer,
    'late' => Colors.amber.shade200,
    'excused' => theme.colorScheme.secondaryContainer,
    _ => Colors.green.shade100,
  };
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.existing, required this.canTake, required this.isAdmin});

  final RollCall? existing;
  final bool canTake;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final e = existing;
    final theme = Theme.of(context);
    final time = e == null ? '' : DateFormat.jm().format(e.editWindowEndsAt.toLocal());
    final String text;
    IconData icon = Icons.info_outline;
    if (e == null) {
      text = canTake ? 'Not taken yet.' : 'No attendance recorded for this day and period.';
    } else if (e.windowOpen) {
      text = 'Saved${e.takenBy == null ? '' : ' by ${e.takenBy}'}. Corrections allowed until $time.';
      icon = Icons.timer_outlined;
    } else {
      text =
          'Saved${e.takenBy == null ? '' : ' by ${e.takenBy}'}. The correction window closed at $time.'
          '${isAdmin ? ' As an admin you can still change it, with a reason.' : ' Only an admin can change it now.'}';
      icon = Icons.lock_outline;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(text, key: const Key('attendance-status'))),
            ],
          ),
          if (e?.clockSkew ?? false)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                "This phone's clock was more than 10 minutes off when saving; flagged for admin review.",
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }
}
