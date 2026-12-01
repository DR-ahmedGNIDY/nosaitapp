import 'package:basketball_academy/features/attendance/presentation/screens/attendance_roster_screen.dart';
import 'package:flutter_test/flutter_test.dart';

RosterRow _row(String id, String name, {String? group, bool scheduled = true, bool present = false}) =>
    RosterRow.fromJson({
      'id': id,
      'fullName': name,
      'playerCode': 'Y-000$id',
      'groupId': group,
      'scheduledToday': scheduled,
      'presentToday': present,
      'subscriptionState': 'active',
    });

void main() {
  final rows = [
    _row('1', 'أحمد علي', group: 'g1'),
    _row('2', 'إسلام حسن', group: 'g2', scheduled: false),
    _row('3', 'فاطمة', present: true),
  ];

  test('group filter: all / one group / without group', () {
    expect(filterRoster(rows).length, 3);
    expect(filterRoster(rows, groupId: 'g1').map((r) => r.id), ['1']);
    expect(filterRoster(rows, groupId: 'none').map((r) => r.id), ['3']);
  });

  test('scheduled-today filter (default view)', () {
    expect(filterRoster(rows, scheduledOnly: true).map((r) => r.id), ['1', '3']);
  });

  test('loose Arabic search by name or code', () {
    expect(filterRoster(rows, query: 'احمد').map((r) => r.id), ['1']);
    expect(filterRoster(rows, query: 'اسلام').map((r) => r.id), ['2']);
    expect(filterRoster(rows, query: 'فاطمه').map((r) => r.id), ['3']);
    expect(filterRoster(rows, query: 'y-0002').map((r) => r.id), ['2']);
  });

  test('row parsing defaults', () {
    final r = RosterRow.fromJson({'id': 'x', 'fullName': 'س', 'playerCode': 'Y-1'});
    expect(r.presentToday, isFalse);
    expect(r.subscriptionState, 'none');
    expect(r.attendanceId, isNull);
  });
}
