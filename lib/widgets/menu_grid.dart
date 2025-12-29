import 'package:flutter/material.dart';
import '../ui/features/profile/profile_screen.dart';

class MenuGrid extends StatelessWidget {
  const MenuGrid({super.key});

  @override
  Widget build(BuildContext context) {
    // Define menu items here
    final List<Map<String, dynamic>> menuItems = [
      {
        "icon": Icons.add_circle_outline,
        "label": "Input\nKinerja",
        "color": Colors.blue,
        "onTap": () {
          // Navigate to Input Activity
          // Navigator.push(context, MaterialPageRoute(builder: (context) => const InputActivityScreen()));
        }
      },
      {
        "icon": Icons.history,
        "label": "Riwayat",
        "color": Colors.orange,
        "onTap": () {
          // Navigate to History
        }
      },
      {
        "icon": Icons.bar_chart,
        "label": "Laporan",
        "color": Colors.purple,
        "onTap": () {
          // Navigate to Reports
        }
      },
      {
        "icon": Icons.person_outline,
        "label": "Profil",
        "color": Colors.green,
        "onTap": () {
          Navigator.push(context, MaterialPageRoute(builder: (context) => const ProfileScreen()));
        }
      },
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: menuItems.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4, // 4 items per row
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 0.8, // Adjust height vs width
      ),
      itemBuilder: (context, index) {
        final item = menuItems[index];
        return GestureDetector(
          onTap: item['onTap'],
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              Container(
                height: 56,
                width: 56,
                decoration: BoxDecoration(
                  color: (item['color'] as Color).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  item['icon'],
                  color: item['color'],
                  size: 28,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                item['label'],
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                maxLines: 2,
              ),
            ],
          ),
        );
      },
    );
  }
}