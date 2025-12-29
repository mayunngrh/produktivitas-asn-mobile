import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../logic/auth_provider.dart';
import '../../dashboard/dashboard_screen.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key});

  @override
  Widget build(BuildContext context) {
    // Get the dynamic user name from AuthProvider
    final userName = context.watch<AuthProvider>().userName;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Make header text flexible to avoid overflow on long names
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Selamat Datang!", style: AppTextStyles.bodySmall),
              // Name with ellipsis
              Text(
                userName,
                style: AppTextStyles.h2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
              ),
            ],
          ),
        ),
        // Keep small action icons simple (search, bell, badge to profile)
        Row(
          children: [
            IconButton(
              icon: Icon(Icons.search, color: AppColors.primaryBlue),
              onPressed: () {},
            ),
            IconButton(
              icon: const Icon(Icons.notifications_none, color: AppColors.primaryBlue),
              onPressed: () {},
            ),
            IconButton(
              icon: const Icon(Icons.badge, color: AppColors.primaryBlue),
              tooltip: 'Verification ASN',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const DashboardScreen(),
                  ),
                );
              },
            ),
          ],
        ),
      ],
    );
  }
}