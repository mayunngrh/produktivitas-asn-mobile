import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:produktivitas_asn_mobile/logic/asn_provider.dart';
import 'package:produktivitas_asn_mobile/ui/features/dashboard/widgets/productivity_card.dart';

class TestAsnProvider extends AsnProvider {
  double? _nilaiTpp;

  @override
  double? get nilaiTpp => _nilaiTpp;

  void setTpp(double? value) {
    _nilaiTpp = value;
    notifyListeners();
  }
}

void main() {
  testWidgets('shows an estimated TPP only when an amount is configured',
      (tester) async {
    final asn = TestAsnProvider();
    addTearDown(asn.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AsnProvider>.value(
        value: asn,
        child: const MaterialApp(
          home: Scaffold(body: ProductivityCard(productivity: 80)),
        ),
      ),
    );

    expect(find.text('TPP penuh belum diatur'), findsOneWidget);
    expect(find.textContaining('Rp '), findsNothing);

    asn.setTpp(4000000);
    await tester.pump();
    expect(find.textContaining('Rp 1.920.000'), findsOneWidget);
    expect(find.text('TPP penuh belum diatur'), findsNothing);

    asn.setTpp(0);
    await tester.pump();
    expect(find.textContaining('Rp 0'), findsOneWidget);
  });
}
