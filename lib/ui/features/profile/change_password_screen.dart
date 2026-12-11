import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../logic/auth_provider.dart';
import '../auth/login_screen.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate() || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context
          .read<AuthProvider>()
          .changePassword(_current.text, _next.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Password berhasil diubah. Silakan login kembali.')));
      Navigator.pushAndRemoveUntil(context,
          MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ganti Password')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
            key: _form,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                      controller: _current,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      decoration:
                          const InputDecoration(labelText: 'Password saat ini'),
                      validator: (value) => value == null || value.isEmpty
                          ? 'Password saat ini wajib diisi'
                          : null),
                  const SizedBox(height: 16),
                  TextFormField(
                      controller: _next,
                      obscureText: true,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: const InputDecoration(
                          labelText: 'Password baru (minimal 12 karakter)'),
                      validator: (value) {
                        if (value == null || value.runes.length < 12) {
                          return 'Password minimal 12 karakter';
                        }
                        if (utf8.encode(value).length > 72) {
                          return 'Password maksimal 72 byte';
                        }
                        return null;
                      }),
                  const SizedBox(height: 16),
                  TextFormField(
                      controller: _confirm,
                      obscureText: true,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: const InputDecoration(
                          labelText: 'Konfirmasi password baru'),
                      validator: (value) => value != _next.text
                          ? 'Konfirmasi password tidak cocok'
                          : null),
                  const SizedBox(height: 16),
                  if (_error != null)
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  const Text(
                      'Anda akan diminta login kembali setelah password diubah.'),
                  const SizedBox(height: 16),
                  FilledButton(
                      onPressed: _saving ? null : _submit,
                      child: Text(_saving ? 'Menyimpan…' : 'Simpan Password')),
                ])),
      ),
    );
  }
}
