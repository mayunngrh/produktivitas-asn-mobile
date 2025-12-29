import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import '../../../logic/activity_provider.dart';
import '../../../data/models/activity_model.dart';
import '../../../core/theme/app_colors.dart';

class ActivityDetailScreen extends StatefulWidget {
  final ActivityModel activity;

  const ActivityDetailScreen({
    super.key,
    required this.activity,
  });

  @override
  State<ActivityDetailScreen> createState() => _ActivityDetailScreenState();
}

class _ActivityDetailScreenState extends State<ActivityDetailScreen> {
  final _picker = ImagePicker();
  bool _isUploading = false;

  Future<void> _uploadEvidence() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1920,
        maxHeight: 1080,
        imageQuality: 85,
      );

      if (pickedFile == null) return;

      final file = File(pickedFile.path);
      final fileSize = await file.length();

      // Check file size (max 10MB)
      if (fileSize > 10 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ukuran file maksimal 10MB'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      setState(() => _isUploading = true);

      final provider = context.read<ActivityProvider>();
      final result = await provider.uploadEvidence(widget.activity.id, file);

      setState(() => _isUploading = false);

      if (!mounted) return;

      if (result != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Bukti berhasil diunggah!'),
            backgroundColor: Colors.green,
          ),
        );
        setState(() {}); // Refresh UI
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.error ?? 'Gagal mengunggah bukti'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      setState(() => _isUploading = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showEvidenceOptions() {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            if (widget.activity.evidenceUrl != null ||
                widget.activity.evidencePath != null)
              ListTile(
                leading: const Icon(Icons.visibility),
                title: const Text('Lihat Bukti'),
                onTap: () {
                  Navigator.pop(context);
                  _viewEvidence();
                },
              ),
            ListTile(
              leading: const Icon(Icons.upload),
              title: Text(
                (widget.activity.evidenceUrl != null ||
                        widget.activity.evidencePath != null)
                    ? 'Ganti Bukti'
                    : 'Unggah Bukti',
              ),
              onTap: () {
                Navigator.pop(context);
                _uploadEvidence();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _viewEvidence() {
    // Show evidence in a dialog or new screen
    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: const Text('Bukti Aktivitas'),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            if (widget.activity.evidencePath != null)
              Image.file(
                File(widget.activity.evidencePath!),
                fit: BoxFit.contain,
              )
            else if (widget.activity.evidenceUrl != null)
              Image.network(
                widget.activity.evidenceUrl!,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                },
                errorBuilder: (context, error, stackTrace) {
                  return const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Text('Gagal memuat bukti'),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ActivityProvider>();

    // Get updated activity from provider
    final currentActivity = provider.getActivityById(widget.activity.id) ?? widget.activity;

    final isInProgress = currentActivity.status == ActivityStatus.inProgress;
    final statusColor = isInProgress ? Colors.orange : Colors.green;
    final statusText = isInProgress ? 'Berlangsung' : 'Selesai';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail Aktivitas'),
        backgroundColor: AppColors.primaryBlue,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status Banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: statusColor.withOpacity(0.1),
              child: Row(
                children: [
                  Icon(
                    isInProgress ? Icons.timer : Icons.check_circle,
                    color: statusColor,
                    size: 32,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          statusText,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        // if (isInProgress)
                        //   Text(
                        //     'Durasi: ${_formatDuration(currentActivity.getDuration)}',
                        //     style: TextStyle(
                        //       color: statusColor,
                        //       fontSize: 14,
                        //     ),
                        //   ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Main Info Section
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Description
                  _buildSectionTitle('Deskripsi'),
                  const SizedBox(height: 8),
                  Text(
                    currentActivity.description,
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 24),

                  // Time Info
                  _buildSectionTitle('Waktu'),
                  const SizedBox(height: 8),
                  _buildInfoRow(
                    Icons.login,
                    'Clock In',
                    DateFormat('dd MMM yyyy, HH:mm')
                        .format(currentActivity.startTime),
                  ),
                  if (currentActivity.endTime != null) ...[
                    const SizedBox(height: 8),
                    _buildInfoRow(
                      Icons.logout,
                      'Clock Out',
                      DateFormat('dd MMM yyyy, HH:mm')
                          .format(currentActivity.endTime!),
                    ),
                    // const SizedBox(height: 8),
                    // _buildInfoRow(
                    //   Icons.timer,
                    //   'Durasi',
                    //   _formatDuration(currentActivity.getDuration),
                    // ),
                  ],
                  const SizedBox(height: 24),

                  // Work Plan Info
                  if (currentActivity.workPlanId != null) ...[
                    _buildSectionTitle('Rencana Kerja'),
                    const SizedBox(height: 8),
                    _buildInfoRow(
                      Icons.assignment,
                      'ID',
                      currentActivity.workPlanId!,
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Location Info
                  if (currentActivity.location != null) ...[
                    _buildSectionTitle('Lokasi'),
                    const SizedBox(height: 8),
                    _buildInfoRow(
                      Icons.location_on,
                      'Lokasi',
                      currentActivity.location!,
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Notes
                  if (currentActivity.notes != null &&
                      currentActivity.notes!.isNotEmpty) ...[
                    _buildSectionTitle('Catatan'),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey[300]!),
                      ),
                      child: Text(
                        currentActivity.notes!,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Evidence Section
                  _buildSectionTitle('Bukti Pendukung'),
                  const SizedBox(height: 8),
                  if (currentActivity.evidenceUrl != null ||
                      currentActivity.evidencePath != null)
                    InkWell(
                      onTap: _showEvidenceOptions,
                      child: Container(
                        height: 200,
                        decoration: BoxDecoration(
                          color: Colors.grey[200],
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey[300]!),
                        ),
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: currentActivity.evidencePath != null
                                  ? Image.file(
                                      File(currentActivity.evidencePath!),
                                      width: double.infinity,
                                      height: 200,
                                      fit: BoxFit.cover,
                                    )
                                  : Image.network(
                                      currentActivity.evidenceUrl!,
                                      width: double.infinity,
                                      height: 200,
                                      fit: BoxFit.cover,
                                      errorBuilder:
                                          (context, error, stackTrace) {
                                        return const Center(
                                          child: Text('Gagal memuat bukti'),
                                        );
                                      },
                                    ),
                            ),
                            Positioned(
                              bottom: 8,
                              right: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'Tap untuk lihat',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: _isUploading ? null : _uploadEvidence,
                      icon: _isUploading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload),
                      label: Text(_isUploading ? 'Mengunggah...' : 'Unggah Bukti'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        side: BorderSide(color: Colors.grey[400]!),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: AppColors.primaryBlue,
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Colors.grey[600]),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    if (hours > 0) {
      return '$hours jam $minutes menit';
    }
    return '$minutes menit';
  }
}

