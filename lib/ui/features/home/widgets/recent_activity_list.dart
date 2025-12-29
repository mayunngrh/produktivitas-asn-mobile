import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../logic/verification_provider.dart';
import '../../../../data/models/verification_models.dart';
import '../../verification/verification_detail_screen.dart'; // Import detail screen

class RecentActivityList extends StatelessWidget {
  const RecentActivityList({super.key});

  @override
  Widget build(BuildContext context) {
    // 1. Get Pending Verifications (Tasks from others)
    final verificationProvider = context.watch<VerificationProvider>();
    final pendingList = verificationProvider.pendingVerifications;

    // 2. Define My Own Activities (Placeholder/Mock for now)
    // In a real app, this would come from ActivityProvider
    final myActivities = [
      {"title": "Menyusun Pohon Kinerja", "date": "10 Okt 2025", "status": "approved", "isMine": true},
      {"title": "Mengikuti Apel Pagi", "date": "10 Okt 2025", "status": "approved", "isMine": true},
    ];

    return Column(
      children: [
        // SECTION A: Pending Verifications (From Subordinates)
        if (pendingList.isNotEmpty) ...[
          ...pendingList.map((item) {
            final activity = item['activity'] as VerificationActivity;
            final name = item['subordinateName'] as String;
            final image = item['subordinateImage'] as String;

            return _buildVerificationItem(context, activity, name, image);
          }),
        ],

        // SECTION B: My Activities
        if (myActivities.isNotEmpty) ...[
          ...myActivities.map((data) {
            return _buildMyActivityItem(data);
          }),
        ],

        if (pendingList.isEmpty && myActivities.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: Text("Tidak ada aktivitas terkini.")),
          ),
      ],
    );
  }

  // WIDGET: Card for Other People's Activity (Needs Verification)
  Widget _buildVerificationItem(BuildContext context, VerificationActivity activity, String name, String imageUrl) {
    return GestureDetector(
      onTap: () {
        // Navigate to Detail Screen to Approve/Reject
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
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.orange.withValues(alpha: 0.5)), // Orange border for attention
          boxShadow: [
            BoxShadow(
              color: Colors.orange.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // Subordinate Avatar
            CircleAvatar(
              radius: 18,
              backgroundImage: NetworkImage(imageUrl),
              backgroundColor: Colors.grey.shade200,
            ),
            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                            "Butuh Verifikasi • $name",
                            style: const TextStyle(fontSize: 10, color: Colors.orange, fontWeight: FontWeight.bold),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis
                        ),
                      ),
                      Text(activity.date, style: const TextStyle(fontSize: 10, color: Colors.grey)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    activity.title,
                    style: AppTextStyles.bodyRegular.copyWith(fontWeight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  // WIDGET: Card for My Own Activity
  Widget _buildMyActivityItem(Map<String, dynamic> data) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          // My Icon
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person, color: AppColors.primary, size: 16),
          ),
          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(data["date"], style: const TextStyle(fontSize: 10, color: Colors.grey)),
                Text(data["title"], style: AppTextStyles.bodyRegular.copyWith(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          _buildStatusBadge(data["status"]),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color color = status == 'approved' ? Colors.green : Colors.orange;
    String label = status == 'approved' ? "Selesai" : "Proses";

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }
}