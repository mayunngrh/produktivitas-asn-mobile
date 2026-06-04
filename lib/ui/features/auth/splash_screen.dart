import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../logic/auth_provider.dart';
import '../../main_layout.dart';
import 'login_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const String _splashLogoUrl = 'https://res.cloudinary.com/dlhjmkzi6/image/upload/v1766917841/a9b33b13-5fb4-40fb-a44a-8e5aa2e8ec55.png';
  static const String _localFallback = 'assets/icon/splash_logo.png';

  bool _started = false;
  bool _networkAvailable = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _initAndNavigate();
    }
  }

  Future<void> _initAndNavigate() async {
    // Wait for both a minimum splash duration and try to precache network image (with timeout).
    try {
      final precacheFuture = precacheImage(NetworkImage(_splashLogoUrl), context).then((_) {
        _networkAvailable = true;
      });

      // Timebox precache to avoid long waits on flaky networks
      final precacheWithTimeout = precacheFuture.timeout(const Duration(milliseconds: 1500), onTimeout: () {
        debugPrint('Splash precache timed out, falling back to local asset');
        return;
      });

      // Check for existing session while waiting for splash duration
      final sessionFuture = _checkAndRestoreSession();

      await Future.wait([
        Future.delayed(const Duration(seconds: 2)),
        precacheWithTimeout,
        sessionFuture,
      ]);

      // If network was not available, try precaching the local asset so it's ready to display.
      if (!_networkAvailable) {
        try {
          await precacheImage(const AssetImage(_localFallback), context);
        } catch (e) {
          debugPrint('Local fallback precache failed: $e');
        }
      }
    } catch (e) {
      // If precache fails or times out, still wait the minimum and continue.
      debugPrint('Splash precache error: $e');
      await Future.delayed(const Duration(seconds: 2));
    }

    if (!mounted) return;

    // Navigate based on session restoration result
    final authProvider = context.read<AuthProvider>();
    if (authProvider.isAuthenticated) {
      debugPrint('Splash: Session restored, navigating to MainLayout');
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const MainLayout()),
      );
    } else {
      debugPrint('Splash: No session, navigating to LoginScreen');
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
      );
    }
  }

  Future<void> _checkAndRestoreSession() async {
    try {
      final authProvider = context.read<AuthProvider>();
      final restored = await authProvider.restoreSession();
      if (!restored) {
        debugPrint('Splash: Session restoration failed, will show login');
      }
    } catch (e) {
      debugPrint('Splash: Session check error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFFF8C42), // Orange top
              Color(0xFFFFD166),
            ],
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: ClipOval(
                child: _networkAvailable
                    ? Image.network(
                        _splashLogoUrl,
                        fit: BoxFit.cover,
                        cacheWidth: 320,
                        cacheHeight: 320,
                        errorBuilder: (context, error, stackTrace) {
                          debugPrint('Splash logo load error (network): $error');
                          return Image.asset(_localFallback, fit: BoxFit.cover);
                        },
                      )
                    : Image.asset(_localFallback, fit: BoxFit.cover),
              ),
            ),
          ],
        ),
      ),
    );
  }
}