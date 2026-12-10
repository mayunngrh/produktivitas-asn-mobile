import 'package:flutter/material.dart';

class LateBadge extends StatelessWidget {
  const LateBadge({super.key});

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFCC1717);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: red),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Text(
        'Terlambat',
        style: TextStyle(color: red, fontWeight: FontWeight.bold, fontSize: 11),
      ),
    );
  }
}
