import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../shared/widgets/app_logo.dart';
import '../../shared/inputs/custom_text_field.dart';
import '../../shared/buttons/primary_button.dart';
import 'package:provider/provider.dart';
import '../../../logic/auth_provider.dart';
import '../../../logic/activity_provider.dart';
import '../../main_layout.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _isPasswordVisible = false;
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isLoading = false;

  // --- VALIDATION LOGIC ---
  void _handleLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    // 1. Basic Validation
    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Email dan Password tidak boleh kosong"), backgroundColor: Colors.redAccent),
      );
      return;
    }

    // 2. Show Loading
    setState(() => _isLoading = true);

    // 3. Call AuthProvider for login
    final authProvider = context.read<AuthProvider>();
    final isSuccess = await authProvider.login(email, password);

    // 4. Handle Result
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (isSuccess) {
      // Load activities after successful login
      if (mounted) {
        await context.read<ActivityProvider>().loadActivities();
      }

      // SUCCESS: Go to Dashboard
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const MainLayout()),
        );
      }
    } else {
      // FAILURE: Show Error
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(authProvider.error ?? "Email atau Password salah!"),
            backgroundColor: Colors.red
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 60),

              // Centered Logo
              const Center(child: AppLogo()),

              const SizedBox(height: 40),

              Text("Log in", style: AppTextStyles.h2),

              const SizedBox(height: 20),

              // Email Input
              CustomTextField(
                label: "Email",
                hint: "test@asn.com", // Hint updated to show dummy user
                controller: _emailController,
                suffixIcon: const Icon(Icons.email_outlined, color: AppColors.primaryBlue),
              ),

              const SizedBox(height: 20),

              // Password Input
              CustomTextField(
                label: "Password",
                isPassword: !_isPasswordVisible,
                controller: _passwordController,
                suffixIcon: IconButton(
                  icon: Icon(
                    _isPasswordVisible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    color: Colors.grey,
                  ),
                  onPressed: () {
                    setState(() {
                      _isPasswordVisible = !_isPasswordVisible;
                    });
                  },
                ),
              ),

              const SizedBox(height: 40),

              // Login Button
              PrimaryButton(
                label: "Log in",
                isLoading: _isLoading, // Show loading spinner
                onPressed: _handleLogin,
              ),

              const SizedBox(height: 20),

              // Forgot Password
              Center(
                child: TextButton(
                  onPressed: () {},
                  child: Text(
                    "Lupa Password?",
                    style: AppTextStyles.bodyRegular.copyWith(
                      color: AppColors.primaryBlue,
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