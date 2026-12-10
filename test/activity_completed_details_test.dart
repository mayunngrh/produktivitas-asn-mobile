import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:produktivitas_asn_mobile/data/models/activity_model.dart';
import 'package:produktivitas_asn_mobile/data/services/api_service.dart';
import 'package:produktivitas_asn_mobile/logic/activity_provider.dart';
import 'package:produktivitas_asn_mobile/logic/auth_provider.dart';
import 'package:produktivitas_asn_mobile/ui/features/activity/activity_form_screen.dart';
import 'package:produktivitas_asn_mobile/ui/features/verification/verification_form_screen.dart';

class DetailFixture extends ActivityProvider {
  DetailFixture(this.cached, this.latest);
  final ActivityModel cached;
  final ActivityModel latest;

  @override
  Future<void> loadActivities({
    int? page,
    int? limit,
    String? workPlanId,
    String? dateFrom,
    String? dateTo,
    String? status,
    String? userId,
    String? asnId,
  }) async {}

  @override
  Future<void> fetchUserLocation() async {}

  @override
  Future<void> loadWorkPlans({int? page, int? limit, String? userId}) async {}

  @override
  ActivityModel? getActivityById(String id) => cached;

  @override
  Future<ActivityModel?> getActivity(String id) async => latest;
}

void main() {
  testWidgets('reviewer sees the late reason highlighted in red',
      (tester) async {
    final start = DateTime(2026, 12, 5, 10);
    final late = ActivityModel(
      id: 'activity',
      title: 'Tugas',
      rhk: '',
      description: 'Keterangan',
      startTime: start,
      createdAt: start,
      status: ActivityStatus.inVerification,
      lateReason: 'Alasan terlambat',
    );
    await tester.pumpWidget(ChangeNotifierProvider<ActivityProvider>(
      create: (_) => DetailFixture(late, late),
      child: const MaterialApp(
          home: VerificationFormScreen(activityId: 'activity')),
    ));
    await tester.pumpAndSettle();
    final reason = tester.widget<TextField>(
      find.descendant(
        of: find.byWidgetPredicate((widget) =>
            widget is TextFormField && widget.initialValue == 'Alasan terlambat'),
        matching: find.byType(TextField),
      ),
    );
    expect(reason.decoration?.fillColor, const Color(0xFFFFEBEE));
    expect(
        (reason.decoration?.enabledBorder as OutlineInputBorder)
            .borderSide
            .color,
        const Color(0xFFCC1717));
  });

  testWidgets(
      'completed detail uses refreshed evidence and displays activity information',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final start = DateTime(2026, 12, 5, 10);
    const id = 'dce37f99-2f15-407b-836f-b5127735188e';
    final cached = ActivityModel(
      id: id,
      title: 'Tugas',
      rhk: '',
      description: 'Keterangan',
      startTime: start,
      createdAt: start,
      status: ActivityStatus.inVerification,
    );
    final latest = ActivityModel(
      id: id,
      title: 'Tugas',
      rhk: '',
      description: 'Keterangan',
      startTime: start,
      createdAt: start,
      endTime: start.add(const Duration(minutes: 90)),
      status: ActivityStatus.inVerification,
      lateReason: 'Terlambat karena uji',
      evidenceUrl: 'https://example.test/bukti.pdf',
      location: '-7.95, 112.62',
    );
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ActivityProvider>(
            create: (_) => DetailFixture(cached, latest)),
        ChangeNotifierProvider<AuthProvider>(
            create: (_) => AuthProvider(ApiService())),
      ],
      child: const MaterialApp(
        home: ActivityFormScreen(
            activityId: id, isEditMode: true, readOnly: true),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Waktu Aktivitas'), findsOneWidget);
    expect(find.text('1 jam 30 menit'), findsOneWidget);
    expect(find.text('Terlambat karena uji'), findsOneWidget);
    expect(find.text('Lokasi Mulai Aktivitas'), findsOneWidget);
    expect(find.text('bukti.pdf'), findsOneWidget);
    await tester.ensureVisible(find.text('bukti.pdf'));
    await tester.tap(find.text('bukti.pdf'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(EvidenceViewer), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
