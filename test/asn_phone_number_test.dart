import 'package:flutter_test/flutter_test.dart';
import '../lib/data/models/asn_model.dart';

void main() {
  test('canonical phoneNumber preserves prefixes and serializes correctly', () {
    for (final phone in ['081234567890', '+6281234567890', '6281234567890', '81234567890', '0812-3456 7890']) {
      final asn = AsnModel.fromJson({'id': 'demo', 'name': 'Demo', 'phoneNumber': phone});
      expect(asn.phone, '+6281234567890');
      expect(asn.toJson()['phoneNumber'], '+6281234567890');
    }
  });

  test('legacy and missing numbers remain compatible', () {
    expect(AsnModel.fromJson({'id': 'demo', 'name': 'Demo'}).phone, isNull);
    expect(AsnModel.fromJson({'id': 'demo', 'name': 'Demo', 'phoneNumber': null}).phone, isNull);
    expect(AsnModel.fromJson({'id': 'demo', 'name': 'Demo', 'phone': '081234567890'}).phone, '+6281234567890');
    expect(AsnModel.fromJson({'id': 'demo', 'name': 'Demo', 'phoneNumber': '+6281234567890', 'phone': 'old'}).phone, '+6281234567890');
  });
}
