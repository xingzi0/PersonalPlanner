import 'package:flutter_test/flutter_test.dart';
import 'package:personal_planner/features/custom_plan/domain/custom_plan.dart';

void main() {
  test('凌晨四点前归属前一天', () {
    expect(CustomPlanTime.dateKey(DateTime(2026, 12, 1, 3, 59)), '2026-11-30');
    expect(CustomPlanTime.dateKey(DateTime(2026, 12, 1, 4, 0)), '2026-12-01');
  });

  test('周键固定到周一', () {
    expect(CustomPlanTime.weekKeyForDate('2026-12-01'), '2026-11-30');
    expect(CustomPlanTime.weekKeyForDate('2026-12-06'), '2026-11-30');
    expect(CustomPlanTime.weekKeyForDate('2026-12-07'), '2026-12-07');
  });

  test('一周包含七天', () {
    final dates = CustomPlanTime.datesOfWeek('2026-11-30');
    expect(dates.length, 7);
    expect(dates.first, '2026-11-30');
    expect(dates.last, '2026-12-06');
  });
}
