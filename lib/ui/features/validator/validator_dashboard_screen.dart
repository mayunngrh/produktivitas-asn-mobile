import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../logic/validator_provider.dart';
import 'validator_list_screen.dart';

class ValidatorDashboardScreen extends StatefulWidget {
  const ValidatorDashboardScreen({super.key});

  @override
  State<ValidatorDashboardScreen> createState() => _ValidatorDashboardScreenState();
}

class _ValidatorDashboardScreenState extends State<ValidatorDashboardScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final provider = context.read<ValidatorProvider>();
    await provider.fetchDashboardStats();
    await provider.fetchPendingActivities(limit: 20, offset: 0);
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ValidatorProvider>();
    final stats = provider.dashboard;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard Verifikator'),
        backgroundColor: AppColors.primaryBlue,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _statColumn('Total', stats['total']?.toString() ?? '-'),
                          _statColumn('Approved', stats['approved']?.toString() ?? '-'),
                          _statColumn('Rejected', stats['rejected']?.toString() ?? '-'),
                          _statColumn('Pending', stats['pending']?.toString() ?? '-'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    title: const Text('Aktivitas Menunggu Verifikasi'),
                    trailing: ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const ValidatorListScreen()),
                        );
                      },
                      child: const Text('Selengkapnya'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // show first few pending items
                  if (provider.pendingActivities.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Text('Tidak ada aktivitas menunggu verifikasi', style: AppTextStyles.bodySmall),
                    )
                  else
                    ...provider.pendingActivities.take(4).map((a) => _buildItem(a)).toList(),
                ],
              ),
            ),
    );
  }

  Widget _statColumn(String label, String value) {
    return Column(
      children: [
        Text(value, style: AppTextStyles.h2.copyWith(fontSize: 18)),
        const SizedBox(height: 4),
        Text(label, style: AppTextStyles.bodySmall),
      ],
    );
  }

  Widget _buildItem(dynamic a) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ListTile(
        title: Text(a.title ?? ''),
        subtitle: Text(a.rhk ?? ''),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.check_circle, color: Colors.green),
              onPressed: () async {
                await _confirmApprove(a.id);
              },
            ),
            IconButton(
              icon: const Icon(Icons.cancel, color: Colors.red),
              onPressed: () async {
                await _confirmReject(a.id);
              },
            ),
          ],
        ),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ValidatorListScreen(initialId: a.id)),
          );
        },
      ),
    );
  }

  Future<void> _confirmApprove(String id) async {
    final provider = context.read<ValidatorProvider>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Terima Aktivitas?'),
        content: const Text('Apakah Anda yakin ingin menerima aktivitas ini? (alasan opsional akan ditanyakan)'),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Batal')),
          ElevatedButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Lanjutkan')),
        ],
      ),
    );

    if (ok == true) {
      final reason = await _showReasonDialog(allowEmpty: true);
      try {
        await provider.approveActivity(id, reason: reason);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Berhasil menerima aktivitas')));
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal menerima: $e')));
      }
    }
  }

  Future<void> _confirmReject(String id) async {
    final provider = context.read<ValidatorProvider>();
    final reason = await _showReasonDialog(allowEmpty: false);
    if (reason == null) return;
    try {
      await provider.rejectActivity(id, reason: reason);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Berhasil menolak aktivitas')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal menolak: $e')));
    }
  }

  Future<String?> _showReasonDialog({required bool allowEmpty}) {
    final controller = TextEditingController();
    return showDialog<String?>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(allowEmpty ? 'Alasan (opsional)' : 'Alasan penolakan (wajib)'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          decoration: const InputDecoration(hintText: 'Tulis alasan...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(null), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () {
              final text = controller.text.trim();
              if (!allowEmpty && text.isEmpty) return;
              Navigator.of(c).pop(text);
            },
            child: const Text('Kirim'),
          ),
        ],
      ),
    );
  }
}

