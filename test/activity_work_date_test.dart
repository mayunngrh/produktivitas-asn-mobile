import 'package:flutter_test/flutter_test.dart';
import 'package:produktivitas_asn_mobile/data/models/activity_model.dart';
import 'package:produktivitas_asn_mobile/data/models/validator_activity_model.dart';

void main() {
  test('late status follows the shift deadline and survives cache serialization', () {
    final now = DateTime.now();
    final json = {
      'id': 'timing',
      'title': 'Tugas',
      'clockInTime': now.subtract(const Duration(hours: 9)).toIso8601String(),
      'createdAt': now.toIso8601String(),
      'status': 'IN_PROGRESS',
      'scheduledShiftEnd': now.subtract(const Duration(hours: 4, minutes: 1)).toIso8601String(),
    };
    final overdue = ActivityModel.fromJson(json);
    expect(overdue.isLate, isTrue);
    expect(ActivityModel.fromJson(overdue.toJson()).isLate, isTrue);
    expect(overdue.copyWith(title: 'Updated').isLate, isTrue);
    final inGrace = ActivityModel.fromJson({
      ...json,
      'scheduledShiftEnd': now.subtract(const Duration(hours: 3)).toIso8601String(),
    });
    expect(inGrace.isLate, isFalse);
  });

  test('overnight activity keeps the work date through API and cache reads', () {
    final json = {
      'id': 'overnight',
      'title': 'Patroli malam',
      'date': '2026-10-30T16:00:00.000Z',
      'clockInTime': '2026-11-01T02:00:00+08:00',
      'createdAt': '2026-11-01T02:00:00+08:00',
      'shiftType': 'MALAM',
    };
    final activity = ActivityModel.fromJson(json);
    expect(activity.workDate, DateTime.utc(2026, 10, 31));
    expect(activity.startTime.toUtc(), DateTime.utc(2026, 10, 31, 18));
    expect(activity.copyWith(title: 'Edited').workDate, activity.workDate);
    expect(ActivityModel.fromJson(activity.toJson()).workDate, activity.workDate);
    expect(ValidatorActivityModel.fromJson(json).workDate, activity.workDate);

    final legacy = ActivityModel.fromJson({...json}..remove('date'));
    expect(legacy.workDate, DateTime.utc(2026, 11, 1));
  });
}
