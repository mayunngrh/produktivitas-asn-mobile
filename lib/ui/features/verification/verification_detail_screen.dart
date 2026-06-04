import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../data/models/verification_models.dart';
import '../../../logic/verification_provider.dart';
import '../../../logic/activity_provider.dart';
import '../../../core/services/notification_service.dart';

class VerificationDetailScreen extends StatelessWidget {
  final VerificationActivity activity;

  const VerificationDetailScreen({super.key, required this.activity});

  @override
  Widget build(BuildContext context) {
    // Check if we can edit (only if pending)
    final bool isEditable = activity.status == 'pending';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text("Verifikasi", style: TextStyle(color: Colors.black)),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLabel("Aktivitas"),
            _buildReadOnlyField(activity.title),

            const SizedBox(height: 16),
            _buildLabel("Rencana Hasil Kerja"),
            Consumer<ActivityProvider>(
              builder: (context, activityProvider, child) {
                String rhk = activity.rhk ?? '';
                
                // If rhk is empty, try to resolve from workPlanId
                if (rhk.isEmpty && activity.workPlanId != null && activity.workPlanId!.isNotEmpty) {
                  final workPlan = activityProvider.getWorkPlanById(activity.workPlanId!);
                  if (workPlan != null) {
                    rhk = workPlan.workPlan;
                  }
                }
                
                return _buildReadOnlyField(rhk.isNotEmpty ? rhk : "Tidak tersedia");
              },
            ),

            const SizedBox(height: 16),
            _buildLabel("Keterangan"),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                activity.description ?? "-",
                style: AppTextStyles.bodyRegular,
              ),
            ),

            const SizedBox(height: 16),
            _buildLabel("Bukti Dukung"),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.inputBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.image, color: Colors.grey),
                  const SizedBox(width: 12),
                  const Expanded(child: Text("Bukti_Kerja.png", style: TextStyle(fontWeight: FontWeight.bold))),
                  TextButton(onPressed: () {}, child: const Text("Lihat"))
                ],
              ),
            ),

            const SizedBox(height: 40),

            if (isEditable)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _handleAction(context, false),
                      icon: const Icon(Icons.close, color: Colors.red),
                      label: const Text("Tolak", style: TextStyle(color: Colors.red)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.red),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _handleAction(context, true),
                      icon: const Icon(Icons.check_circle, color: Colors.white),
                      label: const Text("Terima", style: TextStyle(color: Colors.white)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(text, style: const TextStyle(fontSize: 14, color: Colors.grey)),
    );
  }

  Widget _buildReadOnlyField(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.inputBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: AppTextStyles.bodyRegular),
    );
  }

  void _handleAction(BuildContext context, bool isApprove) async {
    final success = await context.read<VerificationProvider>().verifyActivity(activity.id, isApprove);
    if (success && context.mounted) {
      Navigator.pop(context); // Go back to list
      if (isApprove) {
        NotificationService.showSuccess('Aktivitas diterima');
      } else {
        NotificationService.showError('Aktivitas ditolak');
      }
    }
  }
}