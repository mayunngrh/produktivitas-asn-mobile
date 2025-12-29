import 'package:flutter/material.dart';

class PresensiCard extends StatelessWidget {
  final String title;
  final String? value;
  final VoidCallback? onTap;
  final Color startColor;
  final Color endColor;
  final double marginTop; // newly added

  const PresensiCard({
    Key? key,
    this.title = 'Nilai Presensi',
    this.value,
    this.onTap,
    this.startColor = const Color(0xFFFFB13B), // light orange
    this.endColor = const Color(0xFFFFB86B), // deeper orange
    this.marginTop = 12.0, // default top margin
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final displayValue = (value == null || value!.trim().isEmpty) ? '-' : value!;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          // apply the top margin so cards can be stacked with spacing
          margin: EdgeInsets.only(top: marginTop),
          height: 96,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [startColor, endColor],
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                // Colors.black.withOpacity(0.06) -> ARGB 0x0F000000
                color: const Color(0x0F000000),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      displayValue,
                      style: TextStyle(
                        // Colors.white.withOpacity(0.95) -> ARGB 0xF2FFFFFF
                        color: const Color(0xF2FFFFFF),
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        shadows: [
                          Shadow(
                            // Colors.black.withOpacity(0.08) -> ARGB 0x14000000
                            color: const Color(0x14000000),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Right-side circular icon
              GestureDetector(
                onTap: onTap,
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFFFF7D7),
                    boxShadow: [
                      BoxShadow(
                        // Colors.black.withOpacity(0.12) -> ARGB 0x1F000000
                        color: const Color(0x1F000000),
                        blurRadius: 10,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Center(
                      child: Icon(
                        Icons.calendar_today,
                        color: Color(0xFFFFCC00),
                        size: 24,
                      ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

