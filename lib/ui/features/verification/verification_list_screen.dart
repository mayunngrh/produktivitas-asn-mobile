import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../data/models/verification_models.dart';
import 'verification_detail_screen.dart';

class VerificationListScreen extends StatelessWidget {
  final SubordinateModel subordinate;

  const VerificationListScreen({super.key, required this.subordinate});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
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
            // 1. Blue Header Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.primary, // Use your blue color
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "${subordinate.name} - ${subordinate.jobTitle}",
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          subordinate.score,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 48,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: Colors.white.withValues(alpha: 0.2),
                        backgroundImage: NetworkImage(subordinate.imageUrl),
                      ),
                      const SizedBox(height: 4),
                      const Text("Lihat Profil", style: TextStyle(color: Colors.white, fontSize: 10))
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // 2. Timeline List
            // Grouping logic can be added here. For now, simple list.
            Text("Daftar Aktivitas", style: AppTextStyles.h3),
            const SizedBox(height: 12),

            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: subordinate.recentActivities.length,
              itemBuilder: (context, index) {
                final activity = subordinate.recentActivities[index];
                return _buildActivityItem(context, activity);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActivityItem(BuildContext context, VerificationActivity activity) {
    IconData statusIcon;
    Color statusColor;

    switch (activity.status) {
      case 'approved':
        statusIcon = Icons.check_circle;
        statusColor = Colors.green;
        break;
      case 'rejected':
        statusIcon = Icons.cancel;
        statusColor = Colors.red;
        break;
      default:
        statusIcon = Icons.error;
        statusColor = Colors.orange;
    }

    return GestureDetector(
      onTap: () {
        // Only navigate if pending (or allow viewing details for all)
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => VerificationDetailScreen(activity: activity),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: activity.status == 'pending' ? Colors.blue.withValues(alpha: 0.05) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border(left: BorderSide(color: statusColor, width: 4)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(activity.date, style: AppTextStyles.bodySmall),
                  const SizedBox(height: 4),
                  Text(activity.title, style: AppTextStyles.bodyRegular.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            Icon(statusIcon, color: statusColor, size: 28),
          ],
        ),
      ),
    );
  }
}