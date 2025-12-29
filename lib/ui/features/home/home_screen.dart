import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../widgets/verifier_dashboard_section.dart';
import '../../../logic/auth_provider.dart';
import '../../../logic/activity_provider.dart';
import '../dashboard/widgets/productivity_card.dart';
import 'widgets/home_header.dart';
import 'widgets/recent_activity_card.dart'; // Activity card widget

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // 1. Get User Role
    final authProvider = context.watch<AuthProvider>();
    final activityProvider = context.watch<ActivityProvider>();
    final isVerifier =
        authProvider.userJobType == "ASSESS" ||
            authProvider.userJobType == "ASSESS_AND_ASSESSED";

    // Get recent activities (last 5)
    final recentActivities = activityProvider.todayActivities.take(5).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const HomeHeader(),
              const SizedBox(height: 20),

              // Productivity Score Card
              const ProductivityCard(),
              const SizedBox(height: 20),

              // Recent Activities
              Text("Aktivitas Terkini", style: AppTextStyles.h3),
              const SizedBox(height: 12),

              // Activity list
              if (recentActivities.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      "Belum ada aktivitas hari ini",
                      style: AppTextStyles.bodySmall.copyWith(color: Colors.grey),
                    ),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: recentActivities.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    return RecentActivityCard(activity: recentActivities[index]);
                  },
                ),

              // Conditionally Render Verifier Section
              if (isVerifier) ...[
                const SizedBox(height: 30),
                const Divider(),
                const VerifierDashboardSection(),
              ],

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}


