import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../logic/verification_provider.dart';
import '../ui/features/verification/verification_list_screen.dart';

class VerifierDashboardSection extends StatefulWidget {
  const VerifierDashboardSection({super.key});

  @override
  State<VerifierDashboardSection> createState() => _VerifierDashboardSectionState();
}

class _VerifierDashboardSectionState extends State<VerifierDashboardSection> {

  @override
  void initState() {
    super.initState();
    // Fetch subordinates automatically when this widget appears
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<VerificationProvider>().fetchSubordinates();
    });
  }

  @override
  Widget build(BuildContext context) {
    // Watch for data changes
    final provider = context.watch<VerificationProvider>();

    if (provider.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(20.0),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (provider.subordinates.isEmpty) {
      return const SizedBox.shrink(); // Hide if no subordinates
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: Text("Dashboard Verifikator", style: AppTextStyles.h3),
        ),

        // Render a card for each subordinate
        ...provider.subordinates.map((sub) => _buildSubordinateCard(context, sub)),

        const SizedBox(height: 80), // Extra space at bottom
      ],
    );
  }

  Widget _buildSubordinateCard(BuildContext context, dynamic subordinate) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // 1. Header: Name & Score
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Avatar (Optional)
                CircleAvatar(
                  radius: 20,
                  backgroundImage: NetworkImage(subordinate.imageUrl),
                  backgroundColor: Colors.grey.shade200,
                ),
                const SizedBox(width: 12),

                // Name & Job
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        subordinate.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppColors.primary,
                        ),
                      ),
                      Text(
                        subordinate.jobTitle,
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),

                // Score
                Text(
                  subordinate.score,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.warning,
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1, thickness: 1),

          // 2. List of Recent Activities (Preview)
          Container(
            color: const Color(0xFFF8F9FA), // Light grey background
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              children: subordinate.recentActivities.take(3).map<Widget>((activity) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      // Date & Title
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                activity.date,
                                style: const TextStyle(fontSize: 10, color: Colors.grey)
                            ),
                            Text(
                              activity.title,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      // Status Icon
                      _getStatusIcon(activity.status),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),

          // 3. Footer: 'Selengkapnya' Button
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => VerificationListScreen(subordinate: subordinate),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 0,
                ),
                child: const Text("Selengkapnya", style: TextStyle(color: Colors.white)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _getStatusIcon(String status) {
    switch (status) {
      case 'approved':
        return const Icon(Icons.check_circle, color: AppColors.success, size: 20);
      case 'rejected':
        return const Icon(Icons.cancel, color: AppColors.error, size: 20);
      default:
        return const Icon(Icons.error, color: AppColors.warning, size: 20);
    }
  }
}