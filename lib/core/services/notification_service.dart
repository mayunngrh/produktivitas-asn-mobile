import 'package:flutter/material.dart';

class NotificationService {
  NotificationService._();

  // Global key to attach to MaterialApp.scaffoldMessengerKey
  static final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

  static DateTime? _lastShownAt;
  static String? _lastMessage;

  static void _show(String message, Color backgroundColor) {
    if (message.isEmpty) message = 'Terjadi kesalahan';

    final now = DateTime.now();
    if (_lastMessage == message && _lastShownAt != null) {
      final diff = now.difference(_lastShownAt!);
      if (diff.inMilliseconds < 1500) return;
    }

    _lastMessage = message;
    _lastShownAt = now;

    final messenger = scaffoldMessengerKey.currentState;
    // Debug logging to help diagnose missing snackbars
    // ignore: avoid_print
    print('[NotificationService] _show called: "$message"; messengerAttached=${messenger != null}');

    if (messenger == null) {
      // Fallback to print when messenger not yet attached
      // ignore: avoid_print
      print('Notification (fallback): $message');
      return;
    }

    // ignore: avoid_print
    print('[NotificationService] showing SnackBar: "$message"');
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 10.0),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  static void showSuccess(String message) => _show(message, Colors.green);
  static void showError(String message) => _show(message, Colors.red);
  static void showInfo(String message) => _show(message, Colors.blue);
}
