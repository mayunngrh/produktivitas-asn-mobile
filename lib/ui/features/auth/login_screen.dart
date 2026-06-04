import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../shared/widgets/app_logo.dart';
import '../../shared/widgets/loading_overlay.dart';
import '../../shared/inputs/custom_text_field.dart';
import '../../shared/buttons/primary_button.dart';
import 'package:provider/provider.dart';
import '../../../logic/auth_provider.dart';
import '../../../logic/activity_provider.dart';
import '../../../logic/asn_provider.dart';
import '../../main_layout.dart';
import '../../../core/services/notification_service.dart';
import 'dart:async';
import 'package:internet_connection_checker/internet_connection_checker.dart';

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

  // Connectivity
  late final StreamSubscription<ConnectivityResult> _connectivitySubscription;
  bool _snackBarVisible = false;
  bool _lastWasOffline = false; // track previous offline state across events
// track last connectivity type
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _offlineSnackController;
  late final StreamSubscription<InternetConnectionStatus> _internetStatusSubscription;

  // helper to reliably dismiss the persistent offline SnackBar
  void _dismissOfflineSnackBar() {
    // Close any stored controller
    try {
      _offlineSnackController?.close();
    } catch (_) {}
    // Ensure the ScaffoldMessenger removes/hides any current SnackBar
    final messenger = NotificationService.scaffoldMessengerKey.currentState;
    messenger?.hideCurrentSnackBar();
    messenger?.removeCurrentSnackBar();
    _offlineSnackController = null;
    _snackBarVisible = false;
  }

  // helper to show a "back online" notification in the same place as the offline SnackBar
  void _showBackOnlineBanner() {
    final messenger = NotificationService.scaffoldMessengerKey.currentState;
    if (messenger != null) {
      // Ensure any previous snack/banner is removed
      messenger.hideCurrentSnackBar();
      messenger.removeCurrentSnackBar();
      messenger.clearMaterialBanners();

      messenger.showSnackBar(
        SnackBar(
          content: const Text('Koneksi internet kembali'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
    } else {
      NotificationService.showSuccess('Koneksi internet kembali');
    }
  }

  // --- VALIDATION LOGIC ---
  void _handleLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    // 1. Basic Validation
    if (email.isEmpty || password.isEmpty) {
      NotificationService.showError("Email dan Password tidak boleh kosong");
      return;
    }

    // 2. Show Loading
    setState(() => _isLoading = true);

    // *** PERFORMANCE MONITORING ***
    final stopwatch = Stopwatch()..start();

    try {
      // 3. Call AuthProvider for login
      final authProvider = context.read<AuthProvider>();
      final authStartTime = stopwatch.elapsedMilliseconds;
      final isSuccess = await authProvider.login(email, password);
      final authDuration = stopwatch.elapsedMilliseconds - authStartTime;
      print('⏱️ AUTH LOGIN: ${authDuration}ms');

      // 4. Handle Result
      if (!mounted) return;

      if (isSuccess) {
        // Load activities and ASN profile PARALLEL (faster than sequential)
        if (mounted) {
          print('🔵 Starting optimized login data loading at ${stopwatch.elapsedMilliseconds}ms...');

          // OPTIMIZATION: Load only activities in quick parallel load
          // ASN profile will be loaded in background after navigation
          final parallelStartTime = stopwatch.elapsedMilliseconds;
          await Future.wait([
            context.read<ActivityProvider>().loadActivities(limit: 20, page: 1),
            // Skip ASN loading here - will lazy load in background
          ]);
          final parallelDuration = stopwatch.elapsedMilliseconds - parallelStartTime;
          print('⏱️ QUICK LOAD (Activities 20 only): ${parallelDuration}ms');
        }

        // SUCCESS: Go to Dashboard
        print('🟢 Ready to navigate at ${stopwatch.elapsedMilliseconds}ms');
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const MainLayout()),
          );
        }

        // Background lazy loads (after navigation - don't block UI)
        if (mounted) {
          print('🔵 Starting background lazy loads');

          // Load ASN profile in background (fire-and-forget)
          context.read<AsnProvider>().loadCurrentUserAsn().then((_) {
            print('✅ Background ASN profile load completed');
          }).catchError((e) {
            print('❌ Background ASN load error (ignored): $e');
          });
        }

        print('═══════════════════════════════════════════');
        print('📊 TOTAL LOGIN TIME: ${stopwatch.elapsedMilliseconds}ms');
        print('═══════════════════════════════════════════');
      } else {
        // FAILURE: Show Error dan hide loading
        if (mounted) {
          setState(() => _isLoading = false);
          NotificationService.showError(authProvider.error ?? "Email atau Password salah!");
        }
      }
    } catch (e) {
      // ERROR: Hide loading dan tampilkan error
      if (mounted) {
        setState(() => _isLoading = false);
        NotificationService.showError("Terjadi kesalahan: $e");
      }
    }
  }

  @override
  void initState() {
    super.initState();

    // Listen for connectivity changes and show/clear a SnackBar on the login screen
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((ConnectivityResult result) async {
      if (!mounted) return;

      // If connectivity result is 'none', treat as offline immediately
      if (result == ConnectivityResult.none) {
        _lastWasOffline = true;
        if (!_snackBarVisible) {
          _snackBarVisible = true;
          _offlineSnackController = NotificationService.scaffoldMessengerKey.currentState?.showSnackBar(
            SnackBar(
              content: const Text('Tidak ada koneksi internet'),
              backgroundColor: AppColors.primaryBlue,
              behavior: SnackBarBehavior.floating,
              duration: const Duration(days: 1), // keep until connectivity returns
            ),
          );
        }
      } else {
        // Remove any lingering offline SnackBar immediately
        _dismissOfflineSnackBar();
        _lastWasOffline = false;

        // Show "back online" immediately for instant feedback
        _showBackOnlineBanner();

        // Verify real internet asynchronously. If verification fails, re-show offline snack.
        InternetConnectionChecker().hasConnection.then((hasInternet) {
          if (!mounted) return;
          if (!hasInternet) {
            _lastWasOffline = true;
            if (!_snackBarVisible) {
              _snackBarVisible = true;
              _offlineSnackController = NotificationService.scaffoldMessengerKey.currentState?.showSnackBar(
                SnackBar(
                  content: const Text('Tidak ada koneksi internet'),
                  backgroundColor: AppColors.primaryBlue,
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(days: 1),
                ),
              );
            }
          }
        });
      }
    });

    // Also listen directly to InternetConnectionChecker's status changes (real internet),
    // which is often more reliable and faster to detect an actual restored connection.
    _internetStatusSubscription = InternetConnectionChecker().onStatusChange.listen((status) {
      // If we were offline and now the real internet is back, show restored immediately
      if (status == InternetConnectionStatus.connected) {
        if (_lastWasOffline || _snackBarVisible) {
          // Remove any lingering offline SnackBar immediately
          _dismissOfflineSnackBar();
          _lastWasOffline = false;

          _showBackOnlineBanner();
        }
      }
    });

    // Check initial connectivity once after the first frame so the SnackBar appears if already offline
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final hasInternet = await InternetConnectionChecker().hasConnection;
      // initialize last connectivity type
      if (!mounted) return;
      if (!hasInternet && !_snackBarVisible) {
        _snackBarVisible = true;
        _lastWasOffline = true; // mark offline so connectivity events later show restore immediately
        _offlineSnackController = NotificationService.scaffoldMessengerKey.currentState?.showSnackBar(
          SnackBar(
            content: const Text('Tidak ada koneksi internet'),
            backgroundColor: AppColors.primaryBlue,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(days: 1),
          ),
        );
      } else {
        // If initial check finds we are online but _snackBarVisible was true for some reason,
        // ensure we clear and show a short 'back online' message
        if (_snackBarVisible && hasInternet) {
          _dismissOfflineSnackBar();
          _showBackOnlineBanner();
        }
      }
    });
    // update lastConnectivityResult as events come in
    _connectivitySubscription.onData((result) {
    });
  }

  @override
  void dispose() {
    _dismissOfflineSnackBar();
    _connectivitySubscription.cancel();
    _internetStatusSubscription.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          SafeArea(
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
                    isLoading: false, // Removed loading state from button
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

                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
          // Loading Overlay
          if (_isLoading)
            const LoadingOverlay(
              message: 'Memproses Login...',
            ),
        ],
      ),
    );
  }
}
