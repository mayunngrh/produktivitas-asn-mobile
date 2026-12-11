import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:produktivitas_asn_mobile/data/services/api_service.dart';
import 'package:produktivitas_asn_mobile/logic/auth_provider.dart';
import 'package:produktivitas_asn_mobile/ui/features/profile/change_password_screen.dart';

class FakeApi extends ApiService {
  int calls = 0;

  @override
  Future<void> changePassword(String currentPassword, String newPassword) async {
    calls++;
    throw Exception('Password saat ini tidak sesuai');
  }
}

void main() {
  testWidgets('password change checks confirmation and shows safe server errors', (tester) async {
    final api = FakeApi();
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => AuthProvider(api),
      child: const MaterialApp(home: ChangePasswordScreen()),
    ));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'old-password');
    await tester.enterText(fields.at(1), 'new-password-123');
    await tester.enterText(fields.at(2), 'different-password');
    await tester.tap(find.text('Simpan Password'));
    await tester.pump();
    expect(find.text('Konfirmasi password tidak cocok'), findsOneWidget);
    expect(api.calls, 0);
    await tester.enterText(fields.at(2), 'new-password-123');
    await tester.tap(find.text('Simpan Password'));
    await tester.pumpAndSettle();
    expect(api.calls, 1);
    expect(find.text('Password saat ini tidak sesuai'), findsOneWidget);
  });
}
