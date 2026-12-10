import 'package:flutter/material.dart';
import '../../../core/utils/phone_number.dart';

/// Keep the same country-code separation as the web phone field.
class IndonesianPhoneText extends StatelessWidget {
  const IndonesianPhoneText({super.key, required this.phone, this.style});
  final String? phone;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final number = normalizeIndonesianPhone(phone);
    if (number == null || number == '-') return Text('Belum diisi', style: style);
    if (!RegExp(r'^\+62[1-9][0-9]{7,12}$').hasMatch(number)) {
      return Text(number, style: style); // Never invent a country code for invalid legacy data.
    }
    return Semantics(
      label: 'Nomor telepon $number',
      excludeSemantics: true,
      child: Row(
        children: [
          Text('+62', style: style),
          Container(width: 1, height: 18, margin: const EdgeInsets.symmetric(horizontal: 10), color: Colors.grey.shade300),
          Flexible(child: Text(number.substring(3), style: style)),
        ],
      ),
    );
  }
}
