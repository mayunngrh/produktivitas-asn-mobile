import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../data/models/activity_model.dart';

class RecentActivityCard extends StatelessWidget {
  final ActivityModel activity;

  const RecentActivityCard({super.key, required this.activity});

  @override
  Widget build(BuildContext context) {
    final isDone = activity.status == ActivityStatus.done;
    final isInProgress = activity.status == ActivityStatus.inProgress;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDone ? Colors.white : const Color(0xFFE3F2FD),
        borderRadius: BorderRadius.circular(12),
        border: isDone ? Border.all(color: Colors.grey.shade200) : null,
      ),
      child: Row(
        children: [
          // Left side: Activity info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat('dd MMM yyyy, HH:mm').format(activity.startTime),
                  style: AppTextStyles.bodySmall.copyWith(color: Colors.grey),
                ),
                const SizedBox(height: 4),
                Text(
                  activity.title,
                  style: AppTextStyles.bodyRegular.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (activity.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    activity.description,
                    style: AppTextStyles.bodySmall.copyWith(color: Colors.grey),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Right side: Status badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isDone
                  ? AppColors.green
                  : isInProgress
                      ? AppColors.orange
                      : Colors.grey,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              isDone
                  ? 'Selesai'
                  : isInProgress
                      ? 'Sedang Berlangsung'
                      : 'Pending',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

