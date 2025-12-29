import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../logic/asn_provider.dart';

class ProductivityCard extends StatelessWidget {
  final int? completedActivitiesThisMonth;
  final double? baseTppValue;

  const ProductivityCard({
    super.key,
    this.completedActivitiesThisMonth,
    this.baseTppValue,
  });

  @override
  Widget build(BuildContext context) {
    final asnProvider = context.watch<AsnProvider>();

    // Count unique days with completed activities this month
    // (not total activities, but unique days)
    final completedDays =
        completedActivitiesThisMonth ?? asnProvider.completedActivitiesThisMonth ?? 0;

    // Productivity = (completed days / 20 working days) * 100
    // where 20 is the standard working days per month
    final productivity = completedDays > 0
        ? (completedDays / 20) * 100
        : 0.0;

    final now = DateTime.now();
    final monthName = _getIndonesianMonth(now.month);

    final baseTpp = (asnProvider.nilaiTpp ?? baseTppValue) ?? 5000000;
    final estimatedTpp = (baseTpp * 0.60) * (productivity / 100);
    final formattedTpp = _formatRupiah(estimatedTpp);

    final isVerifier = (asnProvider.assessmentType == 'ASSESS' ||
        asnProvider.assessmentType == 'ASSESS_AND_ASSESSED');
    final pendingApprovals = 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Nilai Produktivitas",
                style: AppTextStyles.bodyRegular.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 8),
              Text(
                "${productivity.toStringAsFixed(1)}%",
                style: AppTextStyles.h1.copyWith(
                  fontSize: 48,
                  color: Colors.white,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                "Perkiraan TPP Bulan $monthName : $formattedTpp*",
                style: AppTextStyles.bodySmall.copyWith(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 6),
              if (isVerifier)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.badge, color: Colors.white, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        'Pending Approvals: $pendingApprovals',
                        style: AppTextStyles.bodySmall.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          Positioned(
            right: 0,
            top: 20,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.yellowText,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.star_rounded, color: Colors.red, size: 32),
            ),
          )
        ],
      ),
    );
  }

  String _getIndonesianMonth(int month) {
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember'
    ];
    return months[month - 1];
  }

  String _formatRupiah(double amount) {
    final formatter = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    return formatter.format(amount);
  }
}
