import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../data/models/activity_model.dart';
import '../../../../logic/auth_provider.dart';
import '../../../../logic/activity_provider.dart';
import '../../../../logic/asn_provider.dart';
import '../activity/activity_form_screen.dart';
import '../home/home_screen.dart';
import '../validator/validator_dashboard_screen.dart';
import 'widgets/productivity_card.dart';
import 'widgets/stat_card.dart';
import 'widgets/presensi_card.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _selectedFilter = "Mingguan";

  @override
  void initState() {
    super.initState();
    // Calculate and update productivity stats when screen loads
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateProductivityStats();
    });
  }

  /// Calculate and update monthly activity stats
  void _updateProductivityStats() {
    final activityProvider = context.read<ActivityProvider>();
    final asnProvider = context.read<AsnProvider>();

    // Get all activities
    final allActivities = activityProvider.activities;

    // Get current month and year
    final now = DateTime.now();
    final currentYear = now.year;
    final currentMonth = now.month;

    // Count total activities this month
    final totalThisMonth = allActivities.where((activity) {
      final actDate = activity.startTime;
      return actDate.year == currentYear && actDate.month == currentMonth;
    }).length;

    // Count unique days with completed activities this month
    // Multiple completed activities on the same day count as 1 day
    final completedActivitiesThisMonth = allActivities.where((activity) {
      final actDate = activity.startTime;
      return actDate.year == currentYear &&
          actDate.month == currentMonth &&
          activity.status == ActivityStatus.done;
    }).toList();

    // Get unique days from completed activities
    final uniqueCompletedDays = <int>{};
    for (var activity in completedActivitiesThisMonth) {
      uniqueCompletedDays.add(activity.startTime.day);
    }
    final completedThisMonth = uniqueCompletedDays.length;

    // Update ASN provider with the stats
    asnProvider.setMonthlyActivityStats(
      total: totalThisMonth,
      completed: completedThisMonth,
    );

    print('DEBUG: Updated productivity stats - Total: $totalThisMonth, Completed: $completedThisMonth');
  }

  List<ActivityModel> _getDisplayList(List<ActivityModel> allActivities) {
    final now = DateTime.now();

    // Filter to only include activities created TODAY
    final todayActivities = allActivities.where((activity) {
      final activityDate = activity.startTime;
      return activityDate.year == now.year &&
             activityDate.month == now.month &&
             activityDate.day == now.day;
    }).toList();

    // 1. In-progress first (from today's activities only)
    final inProgress = todayActivities
        .where((a) => a.status == ActivityStatus.inProgress)
        .toList()
        .reversed
        .toList();

    // 2. Done activities from today
    final doneToday = todayActivities
        .where((a) => a.status == ActivityStatus.done)
        .toList()
        .reversed
        .toList();

    // 3. Combine (in-progress first, then done)
    return [...inProgress, ...doneToday];
  }

  // Helper: truncate long strings for compact stat cards
  String _truncate(String? text, {int max = 24}) {
    final t = (text ?? '').trim();
    if (t.isEmpty) return '-';
    if (t.length <= max) return t;
    return t.substring(0, max - 1) + '…';
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final activityProvider = context.watch<ActivityProvider>();
    final allActivities = activityProvider.activities;
    final displayList = _getDisplayList(allActivities);

    // Update productivity stats whenever activities change
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateProductivityStats();
    });

    // Get display name from AuthProvider
    final displayName = authProvider.userName;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Header (simple)
              Row(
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
                          displayName,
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
                        icon: const Icon(Icons.search, color: AppColors.primaryBlue),
                        onPressed: () {},
                      ),
                      IconButton(
                        icon: const Icon(Icons.notifications_none, color: AppColors.primaryBlue),
                        onPressed: () {},
                      ),
                        // IconButton(
                        //   icon: const Icon(Icons.badge, color: AppColors.primaryBlue),
                        //   tooltip: 'Verification ASN',
                        //   onPressed: () {
                        //     Navigator.push(
                        //       context,
                        //       MaterialPageRoute(
                        //         builder: (context) => const ValidatorDashboardScreen(),
                        //       ),
                        //     );
                        //   },
                        // ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 2. Productivity Card
              const ProductivityCard(),
              const PresensiCard(),
              const SizedBox(height: 20),

              // 3. Time Filter (keep chips style)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.primaryBlue),
                    borderRadius: BorderRadius.circular(20),
                    color: Colors.white,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildFilterTab("Mingguan"),
                      _buildFilterTab("Bulanan"),
                      _buildFilterTab("Tahunan"),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // 4. Stats Grid (match design - 2x2 grid)
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                childAspectRatio: 1.6,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                children: [
                  const StatCard(
                    label: "Ranking Produktivitas",
                    value: "12/40",
                    valueColor: AppColors.yellowText,
                    icon: Icons.star,
                    iconBgColor: AppColors.yellowText,
                  ),
                  const StatCard(
                    label: "Ranking Aktivitas",
                    value: "7/40",
                    valueColor: AppColors.green,
                    icon: Icons.check,
                    iconBgColor: AppColors.green,
                  ),
                  StatCard(
                    label: "Nama Jabatan",
                    // value: _truncate(authProvider.userJob, max: 28),
                    value: authProvider.userJob,
                    valueColor: AppColors.blueText,
                    icon: Icons.military_tech,
                    iconBgColor: AppColors.blueText,
                  ),
                  StatCard(
                    label: "OPD",
                    value: _truncate(authProvider.userOpd, max: 28),
                    valueColor: Colors.red,
                    icon: Icons.apartment,
                    iconBgColor: Colors.red,
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // 5. Recent Activity Header
              Text("Aktivitas Terkini", style: AppTextStyles.h3),
              const SizedBox(height: 12),

              // 6. Activity List (keep simple)
              if (displayList.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Text("Tidak ada aktivitas", style: AppTextStyles.bodySmall),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: displayList.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    return _buildActivityItem(context, displayList[index]);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterTab(String text) {
    final isSelected = _selectedFilter == text;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedFilter = text;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.primaryBlue,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildActivityItem(BuildContext context, ActivityModel item) {
    final isDone = item.status == ActivityStatus.done;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDone ? Colors.white : const Color(0xFFE3F2FD),
        borderRadius: BorderRadius.circular(12),
        border: isDone ? Border.all(color: Colors.grey.shade200) : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(DateFormat('dd MMM yyyy').format(item.startTime), style: AppTextStyles.bodySmall),
                const SizedBox(height: 4),
                Text(
                  item.title,
                  style: AppTextStyles.bodyRegular.copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: isDone
                ? null
                : () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ActivityFormScreen(activityId: item.id),
                      ),
                    );
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: isDone ? AppColors.green : AppColors.orange,
              disabledBackgroundColor: AppColors.green,
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            child: Text(
              isDone ? 'Selesai' : 'Selesaikan',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          )
        ],
      ),
    );
  }
}
