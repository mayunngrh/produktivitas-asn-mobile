import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../logic/auth_provider.dart';
import '../../shared/buttons/primary_button.dart';
import '../../shared/widgets/app_logo.dart';
import '../../shared/widgets/indonesian_phone_text.dart';
import '../auth/login_screen.dart';
import '../validator/validator_list_screen.dart';
import 'change_password_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Refresh user profile data
      context.read<AuthProvider>().fetchUserProfile();
    });
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => authProvider.fetchUserProfile(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const SizedBox(height: 20),
                const Center(child: AppLogo()),
                const SizedBox(height: 30),

                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const CircleAvatar(
                        radius: 40,
                        backgroundColor: AppColors.inputBg,
                        child: Icon(Icons.person,
                            size: 40, color: AppColors.primaryBlue),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        authProvider.userName,
                        style: AppTextStyles.h2,
                        textAlign: TextAlign.center,
                      ),
                      if (authProvider.userJob != "-") ...[
                        const SizedBox(height: 4),
                        Text(
                          authProvider.userJob,
                          style: AppTextStyles.bodyRegular
                              .copyWith(color: AppColors.primaryBlue),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      if (authProvider.userOpd != "-") ...[
                        const SizedBox(height: 8),
                        Text(
                          authProvider.userOpd,
                          style: AppTextStyles.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 24),
                      const Divider(),
                      _buildProfileTile(
                          Icons.email_outlined, authProvider.userEmail),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            const Icon(Icons.phone_outlined,
                                color: AppColors.textGray, size: 20),
                            const SizedBox(width: 16),
                            Expanded(
                                child: IndonesianPhoneText(
                                    phone: authProvider.userPhone,
                                    style: AppTextStyles.bodyRegular)),
                          ],
                        ),
                      ),
                      _buildProfileTile(
                          Icons.badge_outlined, "NIP: ${authProvider.userNip}"),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Menu Options
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      _buildMenuTile(
                        context,
                        icon: Icons.lock_outline,
                        title: 'Ganti Password',
                        subtitle: 'Perbarui password akun Anda',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const ChangePasswordScreen())),
                      ),
                      // Show Validator menu only if user's job type suggests validator role
                      if (authProvider.userJobType.toLowerCase() != '-' &&
                          (authProvider.userJobType
                                  .toLowerCase()
                                  .contains('verif') ||
                              authProvider.userJobType
                                  .toLowerCase()
                                  .contains('assess') ||
                              authProvider.userJobType
                                  .toLowerCase()
                                  .contains('validator') ||
                              authProvider.userJobType
                                  .toLowerCase()
                                  .contains('valid')))
                        _buildMenuTile(
                          context,
                          icon: Icons.check_circle_outline,
                          title: 'Verifikasi Aktivitas',
                          subtitle: 'Lihat dan verifikasi aktivitas masuk',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const ValidatorListScreen()),
                            );
                          },
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 40),

                PrimaryButton(
                  label: "Log Out",
                  color: Colors.redAccent,
                  icon: Icons.logout,
                  onPressed: () async {
                    // Logout from auth provider
                    await context.read<AuthProvider>().logout();

                    if (context.mounted) {
                      Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute(
                            builder: (context) => const LoginScreen()),
                        (route) => false,
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileTile(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, color: AppColors.textGray, size: 20),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.bodyRegular,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: AppColors.primary, size: 24),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[600],
          ),
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: onTap,
      ),
    );
  }
}
