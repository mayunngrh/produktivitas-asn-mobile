import 'package:flutter/material.dart';
import '../../../../data/models/activity_model.dart';

/// A wrapping row keeps every shift reachable on narrow screens and large text.
class ShiftTypeSelector extends StatelessWidget {
  const ShiftTypeSelector({super.key, required this.value, this.onChanged});

  final ShiftType value;
  final ValueChanged<ShiftType>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Tipe Shift',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ShiftType.values.map((shift) {
            final (icon, color) = switch (shift) {
              ShiftType.reguler => (Icons.work_outline, Colors.grey.shade700),
              ShiftType.pagi => (
                  Icons.light_mode_outlined,
                  Colors.amber.shade800
                ),
              ShiftType.siang => (Icons.wb_twilight, Colors.orange.shade800),
              ShiftType.malam => (
                  Icons.nightlight_outlined,
                  Colors.indigo.shade700
                ),
            };
            final selected = value == shift;
            return ChoiceChip(
              label: Text(shift.label),
              avatar: selected ? null : Icon(icon, size: 18, color: color),
              selected: selected,
              showCheckmark: true,
              checkmarkColor: Colors.white,
              selectedColor: color,
              backgroundColor: color.withValues(alpha: 0.06),
              labelStyle: TextStyle(color: selected ? Colors.white : color),
              side: BorderSide(
                  color: selected ? color : color.withValues(alpha: 0.5)),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: onChanged == null ? null : (_) => onChanged!(shift),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        Text(
          'Jika sudah ada jadwal kerja, aktivitas mengikuti shift pada jadwal.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (value == ShiftType.malam) ...[
          const SizedBox(height: 4),
          Text(
            'Shift Malam bisa melewati tengah malam, dengan durasi maksimal 16 jam.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
