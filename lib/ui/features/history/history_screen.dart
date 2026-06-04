import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../data/models/activity_model.dart';
import '../../../logic/activity_provider.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Use Selector to only rebuild when the list of "done" activities changes
    final historyItems = context.select<ActivityProvider, List<ActivityModel>>(
      (provider) => provider.activities
          .where((a) => a.status == ActivityStatus.done)
          .toList(),
    );

    // 2. Group by Date
    final Map<String, List<ActivityModel>> grouped = {};
    for (var item in historyItems) {
      final dateKey = DateFormat('d MMM yyyy').format(item.startTime);
      if (!grouped.containsKey(dateKey)) {
        grouped[dateKey] = [];
      }
      grouped[dateKey]!.add(item);
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text("History"),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textDark,
        elevation: 0,
      ),
      body: historyItems.isEmpty
          ? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.history, size: 60, color: Colors.grey),
            const SizedBox(height: 16),
            Text("Belum ada riwayat aktivitas", style: AppTextStyles.bodyRegular),
          ],
        ),
      )
          : ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: grouped.keys.length,
        itemBuilder: (context, index) {
          final dateKey = grouped.keys.elementAt(index);
          final activitiesOnDate = grouped[dateKey]!;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Date Header
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16.0),
                child: Text(
                  dateKey,
                  style: AppTextStyles.h2,
                ),
              ),
              // List of Items for this Date
              ...activitiesOnDate.map((activity) => _buildHistoryItem(activity)),
              const Divider(height: 32, thickness: 1, color: Color(0xFFEEEEEE)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHistoryItem(ActivityModel activity) {
    // Calculate display duration (e.g., "4 Jam")
    final duration = activity.getDuration;
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);

    String timeDisplay = "";
    if (hours > 0) timeDisplay += "$hours Jam ";
    if (minutes > 0) timeDisplay += "$minutes Menit";
    if (timeDisplay.isEmpty) timeDisplay = "< 1 Menit";

    return RepaintBoundary(
      child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFE3F2FD).withValues(alpha: 0.5), // Very light blue
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DateFormat('dd MMM yyyy').format(activity.startTime), // Sub-date
                      style: AppTextStyles.bodySmall.copyWith(fontSize: 10),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      activity.title,
                      style: AppTextStyles.bodyRegular.copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (activity.rhk.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(activity.rhk, style: AppTextStyles.bodySmall),
                    ]
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                timeDisplay,
                style: AppTextStyles.bodyRegular.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          // Verification expiry indicator for in-verification activities
          if (activity.status == ActivityStatus.inVerification) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: (activity.isVerificationExpired ? Colors.red : Colors.orange).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    activity.isVerificationExpired ? Icons.warning_amber : Icons.schedule,
                    size: 14,
                    color: activity.isVerificationExpired ? Colors.red : Colors.orange,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    activity.verificationExpiryLabel ?? '',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: activity.isVerificationExpired ? Colors.red : Colors.orange,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
    );
  }
}