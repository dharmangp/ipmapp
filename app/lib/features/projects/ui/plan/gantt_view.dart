import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/clock.dart';
import '../../../../core/errors/app_error.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/projects_repository.dart';
import '../../logic/gantt_math.dart';
import '../../models/activity.dart';
import '../../models/project.dart';
import '../../state/projects_providers.dart';

const _rowHeight = 40.0;
const _headerHeight = 32.0;
const _labelWidth = 280.0;
const _edgeGrip = 8.0;

/// Timeline of the plan. Managers drag a bar to move it, or its right edge to change its length.
/// Bar keys: `gantt.bar.<activityId>`.
class GanttView extends ConsumerStatefulWidget {
  const GanttView({super.key, required this.project});

  final ProjectDetail project;

  @override
  ConsumerState<GanttView> createState() => _GanttViewState();
}

class _GanttViewState extends ConsumerState<GanttView> {
  double _dayWidth = 24;
  String? _draggingId;
  GanttDragMode _mode = GanttDragMode.move;
  double _dx = 0;

  ProjectDetail get p => widget.project;

  DateTime get _origin {
    var o = p.startDate;
    for (final a in p.allActivities) {
      if (a.plannedStart.isBefore(o)) o = a.plannedStart;
    }
    return o.subtract(const Duration(days: 2));
  }

  DateTime get _finish {
    var f = p.targetDate ?? p.startDate;
    for (final a in p.allActivities) {
      if (a.plannedEnd.isAfter(f)) f = a.plannedEnd;
    }
    return f.add(const Duration(days: 7));
  }

  Future<void> _commit(Activity a) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final r = dragResult(a, _dx, _mode, _dayWidth);
    setState(() {
      _draggingId = null;
      _dx = 0;
    });
    if (r.start == a.plannedStart && r.end == a.plannedEnd) return;
    try {
      final moved = await ref.read(projectsRepositoryProvider).reschedule(a.id, r.start, r.end);
      if (moved > 1) messenger.showSnackBar(SnackBar(content: Text(l10n.activitiesMoved(moved))));
      refreshProject(ref, p.id);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(appErrorMessage(l10n, appErrorFrom(e)))));
    }
  }

  Color _barColor(BuildContext context, Activity a) => switch (a.status) {
        ActivityStatus.done => const Color(0xFF1E9E5A),
        ActivityStatus.inProgress => Theme.of(context).colorScheme.primary,
        ActivityStatus.onHold => const Color(0xFFE8A317),
        ActivityStatus.skipped => Theme.of(context).disabledColor,
        ActivityStatus.notStarted => Theme.of(context).colorScheme.outline,
      };

  Widget _bar(BuildContext context, GanttScale scale, Activity a) {
    final dragging = _draggingId == a.id;
    final shown = dragging ? dragResult(a, _dx, _mode, _dayWidth) : (start: a.plannedStart, end: a.plannedEnd);
    final left = scale.xOf(shown.start);
    final width = (shown.end.difference(shown.start).inDays + 1) * _dayWidth;
    final color = _barColor(context, a);
    final editable = p.canManage;

    Widget body = Container(
      key: Key('gantt.bar.${a.id}'),
      width: width,
      height: _rowHeight - 14,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: (a.status == ActivityStatus.done ? 100 : a.progressPct) / 100,
          child: Container(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6))),
        ),
      ),
    );

    if (editable) {
      body = MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: (d) => setState(() {
            _draggingId = a.id;
            _dx = 0;
            _mode = d.localPosition.dx >= width - _edgeGrip ? GanttDragMode.resizeEnd : GanttDragMode.move;
          }),
          onHorizontalDragUpdate: (d) => setState(() => _dx += d.delta.dx),
          onHorizontalDragEnd: (_) => _commit(a),
          onHorizontalDragCancel: () => setState(() {
            _draggingId = null;
            _dx = 0;
          }),
          child: body,
        ),
      );
    }
    return Positioned(left: left, top: 7, child: Tooltip(message: '${a.code} ${a.name}', child: body));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final today = ref.watch(clockProvider)();
    final scale = GanttScale(origin: _origin, dayWidth: _dayWidth);
    final rows = ganttRows(p.phases);
    final totalDays = _finish.difference(scale.origin).inDays + 1;
    final timelineWidth = totalDays * _dayWidth;
    final height = _headerHeight + rows.length * _rowHeight;
    final fmt = DateFormat('d MMM', Localizations.localeOf(context).toLanguageTag());
    final theme = Theme.of(context);

    final rowIndexById = {for (final r in rows) if (r.activity != null) r.activity!.id: r.rowIndex};

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(children: [
            Text(l10n.ganttZoom),
            const SizedBox(width: 8),
            for (final w in const [12.0, 24.0, 40.0])
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ChoiceChip(
                  key: Key('gantt.zoom.${w.toInt()}'),
                  label: Text(w == 12 ? 'S' : (w == 24 ? 'M' : 'L')),
                  selected: _dayWidth == w,
                  onSelected: (_) => setState(() => _dayWidth = w),
                ),
              ),
          ]),
        ),
        Expanded(
          child: SingleChildScrollView(
            child: SizedBox(
              height: height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Fixed label column.
                  SizedBox(
                    width: _labelWidth,
                    child: Column(children: [
                      const SizedBox(height: _headerHeight),
                      for (final r in rows)
                        SizedBox(
                          height: _rowHeight,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Padding(
                              padding: EdgeInsets.only(left: r.isHeader ? 12 : (r.activity!.parentId == null ? 24 : 40)),
                              child: Text(
                                r.isHeader ? r.phase!.name : '${r.activity!.code}  ${r.activity!.name}',
                                overflow: TextOverflow.ellipsis,
                                style: r.isHeader ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium,
                              ),
                            ),
                          ),
                        ),
                    ]),
                  ),
                  const VerticalDivider(width: 1),
                  // Scrollable timeline.
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: timelineWidth,
                        height: height,
                        child: Stack(children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _GridPainter(
                                scale: scale,
                                totalDays: totalDays,
                                rowCount: rows.length,
                                today: today,
                                line: theme.dividerColor,
                                todayColor: theme.colorScheme.error,
                                arrows: [
                                  for (final r in rows)
                                    if (r.activity != null)
                                      for (final dep in r.activity!.dependsOn)
                                        if (rowIndexById[dep] != null && p.activityById(dep) != null)
                                          (
                                            from: Offset(scale.xOf(p.activityById(dep)!.plannedEnd) + _dayWidth,
                                                _headerHeight + rowIndexById[dep]! * _rowHeight + _rowHeight / 2),
                                            to: Offset(scale.xOf(r.activity!.plannedStart),
                                                _headerHeight + r.rowIndex * _rowHeight + _rowHeight / 2),
                                          ),
                                ],
                                arrowColor: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                              ),
                            ),
                          ),
                          // Week labels.
                          for (var d = 0; d < totalDays; d += 7)
                            Positioned(
                              left: d * _dayWidth + 2,
                              top: 8,
                              child: Text(fmt.format(scale.origin.add(Duration(days: d))), style: theme.textTheme.labelSmall),
                            ),
                          for (final r in rows)
                            if (r.activity != null)
                              Positioned(
                                left: 0,
                                right: 0,
                                top: _headerHeight + r.rowIndex * _rowHeight,
                                height: _rowHeight,
                                child: Stack(clipBehavior: Clip.none, children: [_bar(context, scale, r.activity!)]),
                              ),
                        ]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.scale,
    required this.totalDays,
    required this.rowCount,
    required this.today,
    required this.line,
    required this.todayColor,
    required this.arrows,
    required this.arrowColor,
  });

  final GanttScale scale;
  final int totalDays;
  final int rowCount;
  final DateTime today;
  final Color line;
  final Color todayColor;
  final List<({Offset from, Offset to})> arrows;
  final Color arrowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (var d = 0; d <= totalDays; d += 7) {
      final x = d * scale.dayWidth;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var r = 0; r <= rowCount; r++) {
      final y = _headerHeight + r * _rowHeight;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid..color = line.withValues(alpha: 0.4));
    }
    final tx = scale.xOf(today);
    if (tx >= 0 && tx <= size.width) {
      canvas.drawLine(Offset(tx, 0), Offset(tx, size.height), Paint()
        ..color = todayColor
        ..strokeWidth = 2);
    }
    final arrow = Paint()
      ..color = arrowColor
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    for (final a in arrows) {
      final midX = a.from.dx + 6;
      final path = Path()
        ..moveTo(a.from.dx, a.from.dy)
        ..lineTo(midX, a.from.dy)
        ..lineTo(midX, a.to.dy)
        ..lineTo(a.to.dx, a.to.dy);
      canvas.drawPath(path, arrow);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => true;
}
