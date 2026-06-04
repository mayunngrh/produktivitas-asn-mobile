import 'package:flutter/material.dart';
import 'package:path/path.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../ui/features/activity/activity_form_screen.dart';

class VerifierDashboardSection extends StatelessWidget {
  const VerifierDashboardSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Title
        Text("Dashboard Verifikator", style: AppTextStyles.h3),
        const SizedBox(height: 16),

        // Verifier Cards (Example data - replace with real data from API)
        _buildVerifierCard(
          context,
          name: "Wayan Dharma - Pranata Komputer",
          productivity: "90.1%",
          date: "10 Okt 2025",
          activities: [
            {
              "date": "30 Sept 2025",
              "description": "Mengikluti/Melaksanakan Rapat Internal Perangkat daerah",
              "status": "approved" // green checkmark
            },
            {
              "date": "30 Sept 2025",
              "description": "Menyusun Konsep Naskah Dinas",
              "status": "rejected" // red X
            },
            {
              "date": "30 Sept 2025",
              "description": "Mengikluti/Melaksanakan Rapat Internal Perangkat daerah",
              "status": "pending" // yellow clock
            },
          ],
        ),
        const SizedBox(height: 16),

        _buildVerifierCard(
          context,
          name: "Ludy Osama - Analis Kebijakan",
          productivity: "87.4%",
          date: "10 Okt 2025",
          activities: [
            {
              "date": "30 Sept 2025",
              "description": "Mengikluti/Melaksanakan Rapat Internal Perangkat daerah",
              "status": "approved"
            },
            {
              "date": "30 Sept 2025",
              "description": "Menyusun Konsep Naskah Dinas",
              "status": "rejected"
            },
            {
              "date": "30 Sept 2025",
              "description": "Mengikluti/Melaksanakan Rapat Internal Perangkat daerah",
              "status": "pending"
            },
          ],
        ),
      ],
    );
  }

  Widget _buildVerifierCard(
    BuildContext context, {
    required String name,
    required String productivity,
    required String date,
    required List<Map<String, String>> activities,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primaryBlue, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Name + Productivity
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: AppTextStyles.bodyRegular.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    RichText(
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: "Nilai Produktivitas : ",
                            style: AppTextStyles.bodySmall.copyWith(color: Colors.grey),
                          ),
                          TextSpan(
                            text: productivity,
                            style: AppTextStyles.bodySmall.copyWith(
                              color: Colors.orange,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Profile icon
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withAlpha((0.1 * 255).round()),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.person,
                  color: AppColors.primary,
                  size: 24,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),

          // Date header
          Text(
            date,
            style: AppTextStyles.bodySmall.copyWith(
              color: Colors.grey,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),

          // Activities list
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: activities.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final activity = activities[index];
              return _buildActivityLine(
                date: activity['date'] ?? '',
                description: activity['description'] ?? '',
                status: activity['status'] ?? 'pending',
              );
            },
          ),
          const SizedBox(height: 16),

          // Action Button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () {
                // TODO: Navigate to verification detail
              },
              child: Text(
                "Selengkapnya",
                style: AppTextStyles.bodyRegular.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityLine({
    required String date,
    required String description,
    required String status,
  }) {
    // Status icons
    IconData iconData = Icons.schedule; // pending (clock)
    Color iconColor = AppColors.warning;

    if (status == 'approved') {
      iconData = Icons.check_circle;
      iconColor = AppColors.success;
    } else if (status == 'rejected') {
      iconData = Icons.cancel;
      iconColor = AppColors.error;
    }

    // Make clickable for pending/revision status
    final canVerify = status == 'pending' || status == 'revision';

    Widget rowContent = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Date (small text on left)
        SizedBox(
          width: 50,
          child: Text(
            date,
            style: AppTextStyles.bodySmall.copyWith(
              color: Colors.grey,
              fontSize: 10,
            ),
          ),
        ),
        const SizedBox(width: 8),

        // Description (expanded)
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              description,
              style: AppTextStyles.bodySmall.copyWith(
                fontSize: 11,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(width: 8),

        // Status icon
        Icon(iconData, color: iconColor, size: 18),
      ],
    );

    // Make tappable if can verify
    if (canVerify) {
      return InkWell(
        onTap: () {
          // TODO: Get actual activity ID and navigate
          Navigator.push(
            context as BuildContext,
            MaterialPageRoute(
              builder: (context) => ActivityFormScreen(
                activityId: 'dummy-id', // Replace with actual activity ID
                isVerificatorMode: true,
                initialStatus: status == 'pending'
                    ? VerificationStatus.pending
                    : VerificationStatus.revision,
                readOnly: false,
              ),
            ),
          );
        },
        child: rowContent,
      );
    }

    return rowContent;
  }
}
