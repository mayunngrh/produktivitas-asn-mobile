import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:produktivitas_asn_mobile/data/services/api_service.dart';
import 'package:produktivitas_asn_mobile/logic/auth_provider.dart';
import 'package:produktivitas_asn_mobile/ui/features/profile/profile_screen.dart';

class DemoAuthProvider extends AuthProvider {
  DemoAuthProvider(this.phone) : super(ApiService());
  final String phone;
  @override
  String get userPhone => phone;
  @override
  String get userName => 'Pegawai Demo';
  @override
  String get userEmail => 'demo@example.test';
  @override
  String get userNip => 'DEMO-001';
  @override
  Future<void> fetchUserProfile() async {}
}

void main() {
  for (final phone in ['+6281234567890', '-']) {
    testWidgets('Profile displays phone $phone without a live API', (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => DemoAuthProvider(phone),
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pump();
      if (phone == '-') {
        expect(find.text('Belum diisi'), findsOneWidget);
      } else {
        expect(find.text('+62'), findsOneWidget);
        expect(find.text('81234567890'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
