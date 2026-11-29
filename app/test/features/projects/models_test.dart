import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/features/projects/models/activity.dart';
import 'package:ipmapp/features/projects/models/project.dart';

Map<String, dynamic> activityJson(String id, String code, {String start = '2026-12-03', String end = '2026-12-06', List<String> deps = const []}) => {
      'id': id,
      'phase_id': 'ph1',
      'parent_id': null,
      'code': code,
      'name': 'Activity $code',
      'position': int.parse(code),
      'kind': 'standard',
      'optional': false,
      'status': 'in_progress',
      'progress_pct': 40,
      'owner_id': null,
      'planned_start': start,
      'planned_end': end,
      'actual_start': null,
      'actual_end': null,
      'rooms': ['Kitchen'],
      'notes': null,
      'depends_on': deps,
    };

void main() {
  test('Activity.fromJson reads dates, status and duration', () {
    final a = Activity.fromJson(activityJson('a3', '3'));
    expect(a.days, 4);
    expect(a.status, ActivityStatus.inProgress);
    expect(a.kind, ActivityKind.standard);
    expect(a.plannedStart, DateTime(2026, 12, 3));
    expect(a.rooms, ['Kitchen']);
  });

  test('ProjectDetail.fromJson keeps phase and activity order and dependencies', () {
    final p = ProjectDetail.fromJson({
      'id': 'p1',
      'firm_id': 'f1',
      'name': 'Sharma Residence',
      'status': 'active',
      'type': 'residential',
      'client_name': 'Mr Sharma',
      'client_phone': null,
      'client_email': null,
      'site_address': null,
      'lat': null,
      'lng': null,
      'geofence_m': 70,
      'area_sqft': null,
      'budget_paise': 182000000,
      'start_date': '2026-12-01',
      'target_date': null,
      'pct_complete': 12,
      'health': 'amber',
      'can_manage': true,
      'members': [
        {'user_id': 'u1', 'full_name': 'Asha', 'email': 'a@x.in', 'phone': null, 'roles': ['admin']},
      ],
      'phases': [
        {'id': 'ph1', 'name': 'Phase one', 'position': 1, 'activities': [activityJson('a1', '1'), activityJson('a2', '2', deps: ['a1'])]},
        {'id': 'ph2', 'name': 'Phase two', 'position': 2, 'activities': [activityJson('a3', '3')]},
      ],
    });
    expect(p.phases.map((ph) => ph.name), ['Phase one', 'Phase two']);
    expect(p.phases.first.activities.map((a) => a.id), ['a1', 'a2']);
    expect(p.phases.first.activities[1].dependsOn, ['a1']);
    expect(p.health, Health.amber);
    expect(p.canManage, isTrue);
    expect(p.budgetPaise, 182000000);
    expect(p.members.single.fullName, 'Asha');
  });
}
