import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

class AppLogo extends StatelessWidget {
  final bool isLarge;
  final bool isWhite;

  const AppLogo({super.key, this.isLarge = false, this.isWhite = false});

  static const String _logoUrl = 'https://res.cloudinary.com/dlhjmkzi6/image/upload/v1766882592/Group_1_bpqj2j.png';

  @override
  Widget build(BuildContext context) {
    final double size = isLarge ? 100 : 80;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: AppColors.primary,
              width: 4,
            ),
          ),
          child: ClipOval(
            child: Image.network(
              _logoUrl,
              fit: BoxFit.cover,
              cacheWidth: 200,
              cacheHeight: 200,
              errorBuilder: (_, __, ___) => Center(
                child: Icon(Icons.show_chart_rounded, size: isLarge ? 50 : 40, color: AppColors.primary),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text.rich(
          TextSpan(
            text: 'DIA',
            style: AppTextStyles.h3.copyWith(
              color: isWhite ? Colors.white : AppColors.primary,
              fontWeight: FontWeight.w600,
            ),
            children: [
              TextSpan(
                text: ' Pro-ASN',
                style: TextStyle(fontWeight: FontWeight.w400),
              ),
            ],
          ),
        ),
      ],
    );
  }
}