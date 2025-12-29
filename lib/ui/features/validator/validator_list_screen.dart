import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../logic/validator_provider.dart';
import '../../../data/models/activity_model.dart';

class ValidatorListScreen extends StatefulWidget {
  final String? initialId;
  const ValidatorListScreen({super.key, this.initialId});

  @override
  State<ValidatorListScreen> createState() => _ValidatorListScreenState();
}

class _ValidatorListScreenState extends State<ValidatorListScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final provider = context.read<ValidatorProvider>();
    await provider.fetchPendingActivities(limit: 100, offset: 0);
    setState(() => _loading = false);
    // Optionally open the initial item
    if (widget.initialId != null) {
      // nothing for now
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ValidatorProvider>();
    final list = provider.pendingActivities;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Verifikasi'),
        backgroundColor: AppColors.primaryBlue,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final a = list[index];
                  return _buildCard(a);
                },
              ),
            ),
    );
  }

  Widget _buildCard(ActivityModel a) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(a.title, style: AppTextStyles.bodyRegular.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(a.rhk ?? '', style: AppTextStyles.bodySmall),
            const SizedBox(height: 12),
            Row(
              children: [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.green),
                  onPressed: () => _onApprove(a),
                  child: const Text('Terima'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: () => _onReject(a),
                  child: const Text('Tolak'),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => _buildDetailRoute(a)),
                    );
                  },
                  icon: const Icon(Icons.chevron_right),
                )
              ],
            )
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRoute(ActivityModel a) {
    // Reuse existing activity detail screen if available by id
    return Scaffold(
      appBar: AppBar(title: const Text('Detail Aktivitas')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(a.title, style: AppTextStyles.h3),
            const SizedBox(height: 8),
            Text('RHK: ${a.rhk ?? ''}'),
            const SizedBox(height: 8),
            Text(a.description ?? ''),
            const SizedBox(height: 20),
            Row(
              children: [
                ElevatedButton(
                  onPressed: () => _onApprove(a),
                  child: const Text('Terima'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => _onReject(a),
                  child: const Text('Tolak'),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }

  Future<void> _onApprove(ActivityModel a) async {
    final provider = context.read<ValidatorProvider>();
    final reason = await _showReasonDialog(allowEmpty: true);
    try {
      await provider.approveActivity(a.id, reason: reason);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Berhasil menerima')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e')));
    }
  }

  Future<void> _onReject(ActivityModel a) async {
    final provider = context.read<ValidatorProvider>();
    final reason = await _showReasonDialog(allowEmpty: false);
    if (reason == null) return;
    try {
      await provider.rejectActivity(a.id, reason: reason);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Berhasil menolak')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e')));
    }
  }

  Future<String?> _showReasonDialog({required bool allowEmpty}) {
    final controller = TextEditingController();
    return showDialog<String?>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(allowEmpty ? 'Alasan (opsional)' : 'Alasan (wajib)'),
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

