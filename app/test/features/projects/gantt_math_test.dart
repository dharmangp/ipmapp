import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/features/projects/logic/gantt_math.dart';
import 'package:ipmapp/features/projects/models/activity.dart';

import '../../helpers/fake_projects_repository.dart';

void main() {
  final scale = GanttScale(origin: DateTime(2026, 12, 1), dayWidth: 24);

  test('scale maps dates to pixels and back, snapping to whole days', () {
    expect(scale.xOf(DateTime(2026, 12, 3)), 48);
    expect(scale.dateAt(50), DateTime(2026, 12, 3));
  });

  test('moving a 4-day bar by 70 px shifts it 3 days', () {
    final a = fakeActivity('a3', '3', start: DateTime(2026, 12, 3), days: 4);
    final r = dragResult(a, 70, GanttDragMode.move, 24);
    expect(r.start, DateTime(2026, 12, 6));
    expect(r.end, DateTime(2026, 12, 9));
  });

  test('resizing never puts the end before the start', () {
    final a = fakeActivity('a3', '3', start: DateTime(2026, 12, 3), days: 4);
    final r = dragResult(a, -200, GanttDragMode.resizeEnd, 24);
    expect(r.start, DateTime(2026, 12, 3));
    expect(r.end, DateTime(2026, 12, 3));
    final s = dragResult(a, 500, GanttDragMode.resizeStart, 24);
    expect(s.start, DateTime(2026, 12, 6));
  });

  test('rows are a header per phase followed by its activities', () {
    final rows = ganttRows([
      Phase(id: 'p1', name: 'One', position: 1, activities: [fakeActivity('a', '1'), fakeActivity('b', '2')]),
      Phase(id: 'p2', name: 'Two', position: 2, activities: [fakeActivity('c', '3'), fakeActivity('d', '4')]),
    ]);
    expect(rows.length, 6);
    expect(rows.map((r) => r.isHeader), [true, false, false, true, false, false]);
    expect(rows.map((r) => r.rowIndex), [0, 1, 2, 3, 4, 5]);
  });

  test('hideSkipped drops skipped activities', () {
    final rows = ganttRows([
      Phase(id: 'p1', name: 'One', position: 1, activities: [
        fakeActivity('a', '1'),
        fakeActivity('b', '2', status: ActivityStatus.skipped),
      ]),
    ], hideSkipped: true);
    expect(rows.where((r) => !r.isHeader).length, 1);
  });
}
