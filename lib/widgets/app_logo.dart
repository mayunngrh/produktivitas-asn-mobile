import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';

class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 100});

  static const String _logoUrl = 'https://res.cloudinary.com/dlhjmkzi6/image/upload/v1766882592/Group_1_bpqj2j.png';

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.primary, width: 4),
          ),
          child: ClipOval(
            child: Image.network(
              _logoUrl,
              fit: BoxFit.cover,
              cacheWidth: 200,
              cacheHeight: 200,
              errorBuilder: (_, __, ___) => Center(
                child: Icon(Icons.show_chart_rounded, color: AppColors.primary, size: size * 0.4),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        RichText(
          text: TextSpan(
            style: const TextStyle(fontSize: 20, fontFamily: 'Inter'),
            children: [
              TextSpan(text: 'DIA ', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
              TextSpan(text: 'Pro-ASN', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w400)),
            ],
          ),
        ),
      ],
    );
  }
}