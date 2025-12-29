import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../data/models/activity_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../logic/validator_provider.dart';

class ValidatorDetailScreen extends StatelessWidget {
  final ActivityModel activity;
  const ValidatorDetailScreen({super.key, required this.activity});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<ValidatorProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Verifikasi'), backgroundColor: AppColors.primaryBlue),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.primaryBlue, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  Expanded(
                    child: Text(activity.title, style: AppTextStyles.h2.copyWith(color: Colors.white)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text('RHK', style: AppTextStyles.bodySmall),
            const SizedBox(height: 4),
            Text(activity.rhk, style: AppTextStyles.bodyRegular),
            const SizedBox(height: 12),
            Text('Keterangan', style: AppTextStyles.bodySmall),
            const SizedBox(height: 4),
            Text(activity.description, style: AppTextStyles.bodyRegular),
            const SizedBox(height: 20),
            Row(
              children: [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.green),
                  onPressed: () async {
                    final reason = await _showReasonDialog(context, allowEmpty: true);
                    try {
                      await provider.approveActivity(activity.id, reason: reason);
                      if (context.mounted) Navigator.of(context).pop();
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e')));
                    }
                  },
                  child: const Text('Terima'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: () async {
                    final reason = await _showReasonDialog(context, allowEmpty: false);
                    if (reason == null) return;
                    try {
                      await provider.rejectActivity(activity.id, reason: reason);
                      if (context.mounted) Navigator.of(context).pop();
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e')));
                    }
                  },
                  child: const Text('Tolak'),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }

  Future<String?> _showReasonDialog(BuildContext context, {required bool allowEmpty}) {
    final controller = TextEditingController();
    return showDialog<String?>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(allowEmpty ? 'Alasan (opsional)' : 'Alasan (wajib)'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          decoration: const InputDecoration(hintText: 'Tulis alasan...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(null), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () {
              final text = controller.text.trim();
              if (!allowEmpty && text.isEmpty) return;
              Navigator.of(c).pop(text);
            },
            child: const Text('Kirim'),
          ),
        ],
      ),
    );
  }
}
