import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/activity/activity_list_screen.dart';
import 'features/history/history_screen.dart'; // Placeholder for now
import 'features/profile/profile_screen.dart'; // Placeholder for now

class MainLayout extends StatefulWidget {
  const MainLayout({super.key});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  int _currentIndex = 0;
  final GlobalKey<DashboardScreenState> _dashboardKey =
      GlobalKey<DashboardScreenState>();

  late final List<Widget> _pages = [
    DashboardScreen(key: _dashboardKey),
    const ActivityListScreen(),
    const HistoryScreen(),
    const ProfileScreen(),
  ];

  void _onTabTapped(int index) {
    final previousIndex = _currentIndex;
    setState(() => _currentIndex = index);
    // Re-pull dashboard aggregates whenever the user returns to the Home tab,
    // so rankings / stats reflect actions taken on other tabs.
    if (index == 0 && previousIndex != 0) {
      _dashboardKey.currentState?.refreshDashboard();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pages[_currentIndex],
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: _onTabTapped,
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: AppColors.primary,
          unselectedItemColor: Colors.grey.shade400,
          showSelectedLabels: false,
          showUnselectedLabels: false,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_rounded, size: 28),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.show_chart_rounded, size: 28),
              label: 'Stats',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.description_outlined, size: 28),
              label: 'History',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline_rounded, size: 28),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}