import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../data/models/activity_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../logic/validator_provider.dart';
import '../../../core/services/notification_service.dart';

class ValidatorDetailScreen extends StatelessWidget {
  final ActivityModel activity;
  const ValidatorDetailScreen({super.key, required this.activity});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<ValidatorProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Verifikasi'), backgroundColor: AppColors.primaryBlue),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.primaryBlue, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  Expanded(
                    child: Text(activity.title, style: AppTextStyles.h2.copyWith(color: Colors.white)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text('RHK', style: AppTextStyles.bodySmall),
            const SizedBox(height: 4),
            Text(activity.rhk, style: AppTextStyles.bodyRegular),
            const SizedBox(height: 12),
            Text('Keterangan', style: AppTextStyles.bodySmall),
            const SizedBox(height: 4),
            Text(activity.description, style: AppTextStyles.bodyRegular),
            _LocationRow(location: activity.location),
            const SizedBox(height: 12),
            Text('Diverifikasi pada', style: AppTextStyles.bodySmall),
            const SizedBox(height: 4),
            Text(
              activity.verifiedAt == null
                  ? 'Belum diverifikasi'
                  : DateFormat('dd MMM yyyy, HH:mm').format(activity.verifiedAt!),
              style: AppTextStyles.bodyRegular,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.green),
                  onPressed: () async {
                    final reason = await _showReasonDialog(context, allowEmpty: true);
                    try {
                      await provider.approveActivity(activity.id, reason: reason);
                      if (context.mounted) Navigator.of(context).pop();
                    } catch (e) {
                      NotificationService.showError('Gagal: $e');
                    }
                  },
                  child: const Text('Terima'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: () async {
                    final reason = await _showReasonDialog(context, allowEmpty: false);
                    if (reason == null) return;
                    try {
                      await provider.rejectActivity(activity.id, reason: reason);
                      if (context.mounted) Navigator.of(context).pop();
                    } catch (e) {
                      NotificationService.showError('Gagal: $e');
                    }
                  },
                  child: const Text('Tolak'),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }

  Future<String?> _showReasonDialog(BuildContext context, {required bool allowEmpty}) {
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

/// Renders the activity's clock-in coordinates with a tap-to-open Maps button.
/// Silently hides itself when the stored value is missing or unparseable so
/// older records (clocked in before the feature shipped) don't show an empty row.
class _LocationRow extends StatelessWidget {
  final String? location;
  const _LocationRow({required this.location});

  @override
  Widget build(BuildContext context) {
    final coords = _parseCoords(location);
    if (coords == null) return const SizedBox.shrink();
    final (lat, lng) = coords;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Lokasi Pengerjaan', style: AppTextStyles.bodySmall),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F5F5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.location_on_outlined, size: 18, color: Colors.black54),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}',
                    style: AppTextStyles.bodyRegular,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _openInMaps(context, lat, lng),
                  icon: const Icon(Icons.map_outlined, size: 16),
                  label: const Text('Lihat di Peta'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static (double, double)? _parseCoords(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parts = trimmed.split(',');
    if (parts.length != 2) return null;
    final lat = double.tryParse(parts[0].trim());
    final lng = double.tryParse(parts[1].trim());
    if (lat == null || lng == null) return null;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
    return (lat, lng);
  }

  Future<void> _openInMaps(BuildContext context, double lat, double lng) async {
    final uri = Uri.parse('https://www.google.com/maps?q=$lat,$lng');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      NotificationService.showError('Tidak dapat membuka peta');
    }
  }
}
