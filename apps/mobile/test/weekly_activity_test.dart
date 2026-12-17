import 'package:flutter_test/flutter_test.dart';
import 'package:svaram/features/usage/usage_controller.dart';

void main() {
  final rows = List.generate(
      7,
      (i) => <String, dynamic>{
            'date': '2026-12-${14 + i}',
            'seconds': [18, 42, 90, 0, 0, 0, 0][i],
            'isToday': i == 2,
          });

  test('weekly minutes are calculated once from total recorded seconds', () {
    final usage = UsageSummaryModel.fromJson({'weeklyActivity': rows});
    expect(usage.weeklyTotalMinutes, 3);
    expect(usage.resolvedWeeklyActivity.first.seconds, 18);
    expect(usage.resolvedWeeklyActivity[2].minutes, 2);
    expect(usage.resolvedWeeklyActivity[2].isToday, isTrue);
    expect(usage.resolvedWeeklyActivity.last.seconds, 0);
  });

  test('incomplete or duplicated days cannot inflate activity', () {
    expect(parseWeeklyActivity(rows.take(6).toList()), isEmpty);
    expect(parseWeeklyActivity(List.filled(7, rows.first)), isEmpty);
    expect(const UsageSummaryModel.freeDefaults().resolvedWeeklyActivity,
        hasLength(7));
  });
}
