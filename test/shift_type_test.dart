import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:produktivitas_asn_mobile/data/models/activity_model.dart';
import 'package:produktivitas_asn_mobile/data/services/api_service.dart';
import 'package:produktivitas_asn_mobile/ui/features/activity/widgets/shift_type_selector.dart';

void main() {
  test(
      'Legacy records default to REGULER; each shift survives serialization and copy',
      () {
    final legacy = ActivityModel.fromJson({'id': 'legacy', 'title': 'Legacy'});
    expect(legacy.shiftType, ShiftType.reguler);
    for (final shift in ShiftType.values) {
      final activity = legacy.copyWith(shiftType: shift);
      expect(ActivityModel.fromJson(activity.toJson()).shiftType, shift);
      expect(activity.copyWith(notes: 'Updated').shiftType, shift);
    }
    expect(ShiftType.fromJson(null), ShiftType.reguler);
    expect(ShiftType.fromJson('UNKNOWN'), ShiftType.reguler);
  });

  test(
      'Clock-in keeps endpoint and sends selected shift, defaulting to REGULER',
      () async {
    final api = ApiService();
    final requests = <RequestOptions>[];
    api.client.interceptors.clear();
    api.client.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) {
      requests.add(options);
      handler.resolve(Response(
          requestOptions: options,
          statusCode: 201,
          data: {'id': 'server-id', ...options.data as Map}));
    }));
    for (final shift in ShiftType.values) {
      await api.clockIn(
          title: 'Test activity',
          workPlanId: 'work-plan',
          shiftType: shift.apiValue);
      expect(requests.last.method, 'POST');
      expect(requests.last.path, '/activity/clock-in');
      expect(requests.last.data['shiftType'], shift.apiValue);
      expect(requests.last.data['workPlanId'], 'work-plan');
    }
    await api.clockIn(title: 'Default activity', workPlanId: 'work-plan');
    expect(requests.last.data['shiftType'], 'REGULER');
    await api.createActivity(workPlanId: 'work-plan', shiftType: 'MALAM');
    expect(requests.last.data['shiftType'], 'MALAM');
    api.client.close();
  });

  testWidgets(
      'Shift controls select MALAM and fit a narrow screen with large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var selected = ShiftType.reguler;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
      child: StatefulBuilder(
          builder: (context, setState) => Padding(
                padding: const EdgeInsets.all(20),
                child: ShiftTypeSelector(
                    value: selected,
                    onChanged: (shift) => setState(() => selected = shift)),
              )),
    ))));
    expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Reguler'))
            .selected,
        isTrue);
    await tester.tap(find.text('Malam'));
    await tester.pumpAndSettle();
    expect(selected, ShiftType.malam);
    expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Malam'))
            .selected,
        isTrue);
    expect(tester.takeException(), isNull);
  });
}
