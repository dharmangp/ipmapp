import '../models/activity.dart';

/// Maps calendar days to horizontal pixels. Dates snap to whole days.
class GanttScale {
  GanttScale({required DateTime origin, required this.dayWidth}) : origin = dateOnly(origin);

  final DateTime origin;
  final double dayWidth;

  double xOf(DateTime d) => dateOnly(d).difference(origin).inDays * dayWidth;

  DateTime dateAt(double x) => origin.add(Duration(days: (x / dayWidth).round()));
}

enum GanttDragMode { move, resizeStart, resizeEnd }

/// New planned dates after dragging a bar by [dxPixels]. Resizing never inverts the bar.
({DateTime start, DateTime end}) dragResult(Activity a, double dxPixels, GanttDragMode mode, double dayWidth) {
  final days = (dxPixels / dayWidth).round();
  final start = a.plannedStart;
  final end = a.plannedEnd;
  switch (mode) {
    case GanttDragMode.move:
      return (start: start.add(Duration(days: days)), end: end.add(Duration(days: days)));
    case GanttDragMode.resizeEnd:
      final e = end.add(Duration(days: days));
      return (start: start, end: e.isBefore(start) ? start : e);
    case GanttDragMode.resizeStart:
      final s = start.add(Duration(days: days));
      return (start: s.isAfter(end) ? end : s, end: end);
  }
}

class GanttRow {
  const GanttRow.header(this.rowIndex, Phase this.phase) : activity = null;
  const GanttRow.activity(this.rowIndex, Activity this.activity) : phase = null;

  final int rowIndex;
  final Phase? phase;
  final Activity? activity;

  bool get isHeader => phase != null;
}

/// A header row per phase followed by its activities (sub-tasks included), in display order.
List<GanttRow> ganttRows(List<Phase> phases, {bool hideSkipped = false}) {
  final rows = <GanttRow>[];
  for (final ph in phases) {
    rows.add(GanttRow.header(rows.length, ph));
    for (final a in ph.activities) {
      if (hideSkipped && a.status == ActivityStatus.skipped) continue;
      rows.add(GanttRow.activity(rows.length, a));
    }
  }
  return rows;
}
