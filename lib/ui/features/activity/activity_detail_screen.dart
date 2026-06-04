import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import '../../../logic/activity_provider.dart';
import '../../../data/models/activity_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/services/notification_service.dart';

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
  bool _isLoadingRejectionReason = false;
  ActivityModel? _currentActivity;

  @override
  void initState() {
    super.initState();
    _currentActivity = widget.activity;
    _ensureRejectionReasonLoaded();
  }

  Future<void> _ensureRejectionReasonLoaded() async {
    if (_currentActivity == null) return;

    final needsReason = (_currentActivity!.status == ActivityStatus.rejected ||
            _currentActivity!.status == ActivityStatus.cancelled) &&
        (_currentActivity!.rejectionReason == null ||
            _currentActivity!.rejectionReason!.trim().isEmpty);

    if (!needsReason) {
      print('DEBUG _ensureRejectionReasonLoaded (detail screen): No need to fetch reason (status=${_currentActivity!.status}, reason="${_currentActivity!.rejectionReason}")');
      return;
    }

    if (_isLoadingRejectionReason) {
      print('DEBUG _ensureRejectionReasonLoaded (detail screen): Already loading, skipping');
      return;
    }

    print('DEBUG _ensureRejectionReasonLoaded (detail screen): Starting fetch for activityId=${_currentActivity!.id}');
    setState(() => _isLoadingRejectionReason = true);

    try {
      final provider = context.read<ActivityProvider>();
      final refreshed = await provider.getActivity(_currentActivity!.id);
      print('DEBUG _ensureRejectionReasonLoaded (detail screen): Got refreshed activity id=${refreshed?.id}, reason="${refreshed?.rejectionReason}"');

      if (!mounted) return;

      if (refreshed != null) {
        setState(() {
          _currentActivity = refreshed;
          _isLoadingRejectionReason = false;
        });
        print('DEBUG _ensureRejectionReasonLoaded (detail screen): Updated _currentActivity with reason');
      } else {
        setState(() => _isLoadingRejectionReason = false);
        print('DEBUG _ensureRejectionReasonLoaded (detail screen): No refreshed activity returned');
      }
    } catch (e) {
      print('DEBUG _ensureRejectionReasonLoaded (detail screen) error: $e');
      if (mounted) setState(() => _isLoadingRejectionReason = false);
    }
  }

  Future<void> _uploadEvidence() async {
    try {
      // Ask user to choose source
      final choice = await showModalBottomSheet<String?>(
        context: context,
        builder: (c) => SafeArea(
          child: Wrap(
            children: [
              ListTile(leading: const Icon(Icons.camera_alt), title: const Text('Kamera'), onTap: () => Navigator.of(c).pop('camera')),
              ListTile(leading: const Icon(Icons.photo_library), title: const Text('Galeri'), onTap: () => Navigator.of(c).pop('gallery')),
              ListTile(leading: const Icon(Icons.attach_file), title: const Text('Pilih File'), onTap: () => Navigator.of(c).pop('file')),
            ],
          ),
        ),
      );

      if (choice == null) return;

      File? file;

      if (choice == 'camera') {
        final XFile? pickedFile = await _picker.pickImage(source: ImageSource.camera, maxWidth: 1920, maxHeight: 1080, imageQuality: 85);
        if (pickedFile != null) file = File(pickedFile.path);
      } else if (choice == 'gallery') {
        final XFile? pickedFile = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 1920, maxHeight: 1080, imageQuality: 85);
        if (pickedFile != null) file = File(pickedFile.path);
      } else if (choice == 'file') {
        final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf','doc','docx','xls','xlsx','jpg','jpeg','png']);
        if (res != null && res.files.isNotEmpty && res.files.first.path != null) file = File(res.files.first.path!);
      }

      if (file == null) return;

      final fileSize = await file.length();

      // Check file size (max 10MB)
      if (fileSize > 10 * 1024 * 1024) {
        if (!mounted) return;
        NotificationService.showInfo('Ukuran file maksimal 10MB');
        return;
      }

      setState(() => _isUploading = true);

      final provider = context.read<ActivityProvider>();
      final result = await provider.uploadEvidence(widget.activity.id, file);

      setState(() => _isUploading = false);

      if (!mounted) return;

      if (result != null) {
        NotificationService.showSuccess('Bukti berhasil diunggah!');
        setState(() {}); // Refresh UI
      } else {
        NotificationService.showError(provider.error ?? 'Gagal mengunggah bukti');
      }
    } catch (e) {
      setState(() => _isUploading = false);
      if (!mounted) return;
      NotificationService.showError('Error: $e');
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
            // If evidence is a PDF (local path or network), use PDF viewer
            if (_isPdfEvidence(widget.activity.evidencePath, widget.activity.evidenceUrl))
              // Show local file if available, otherwise network
              if (widget.activity.evidencePath != null)
                SizedBox(
                  height: 600,
                  child: SfPdfViewer.file(File(widget.activity.evidencePath!)),
                )
              else
                SizedBox(
                  height: 600,
                  child: SfPdfViewer.network(widget.activity.evidenceUrl!),
                )
            else if (widget.activity.evidencePath != null && _isImageEvidence(widget.activity.evidencePath))
              Image.file(
                File(widget.activity.evidencePath!),
                fit: BoxFit.contain,
                cacheWidth: 800,
                cacheHeight: 800,
              )
            else if (widget.activity.evidenceUrl != null && _isImageEvidence(widget.activity.evidenceUrl))
              Image.network(
                widget.activity.evidenceUrl!,
                fit: BoxFit.contain,
                cacheWidth: 800,
                cacheHeight: 800,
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
              )
            else
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.insert_drive_file, size: 48),
                    const SizedBox(height: 12),
                    Text((widget.activity.evidencePath ?? widget.activity.evidenceUrl ?? '').split('/').last),
                  ],
                ),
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
        // No direct edit icon in the detail appbar; editing is performed by tapping the activity card from list.
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status Banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: statusColor.withAlpha((0.1 * 255).round()),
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
                        if (isInProgress)
                          Text(
                            'Durasi: ${_formatDuration(currentActivity.getDuration)}',
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 14,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Rejection/Cancellation Reason Banner (if applicable)
            if ((_currentActivity?.status == ActivityStatus.rejected ||
                 _currentActivity?.status == ActivityStatus.cancelled))
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                color: Colors.red[50],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: Colors.red[700],
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _currentActivity?.status == ActivityStatus.rejected
                              ? 'Alasan Penolakan'
                              : 'Alasan Pembatalan',
                          style: TextStyle(
                            color: Colors.red[700],
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red[200]!),
                      ),
                      child: _isLoadingRejectionReason
                          ? Row(
                              children: const [
                                SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                                SizedBox(width: 10),
                                Text('Memuat alasan penolakan...'),
                              ],
                            )
                          : Text(
                              (_currentActivity?.rejectionReason != null &&
                                      _currentActivity!.rejectionReason!.trim().isNotEmpty)
                                  ? _currentActivity!.rejectionReason!
                                  : 'Alasan penolakan belum tersedia.',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey[800],
                                height: 1.5,
                              ),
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
                  _buildSectionTitle('Waktu Aktivitas'),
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
                    const SizedBox(height: 8),
                    _buildInfoRow(
                      Icons.timer,
                      'Durasi',
                      _formatDuration(currentActivity.getDuration),
                    ),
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
                              child: Builder(builder: (context) {
                                // Determine if evidence is an image or a non-image (e.g., PDF)
                                final local = currentActivity.evidencePath;
                                final url = currentActivity.evidenceUrl;
                                bool isImage = false;
                                if (local != null) {
                                  final lp = local.toLowerCase();
                                  isImage = lp.endsWith('.jpg') || lp.endsWith('.jpeg') || lp.endsWith('.png');
                                } else if (url != null) {
                                  final lu = url.toLowerCase();
                                  isImage = lu.endsWith('.jpg') || lu.endsWith('.jpeg') || lu.endsWith('.png');
                                }

                                if (isImage) {
                                  if (local != null) {
                                    return Image.file(
                                      File(local),
                                      width: double.infinity,
                                      height: 200,
                                      fit: BoxFit.cover,
                                      cacheWidth: 400,
                                      cacheHeight: 400,
                                    );
                                  }
                                  return Image.network(
                                    url!,
                                    width: double.infinity,
                                    height: 200,
                                    fit: BoxFit.cover,
                                    cacheWidth: 400,
                                    cacheHeight: 400,
                                    errorBuilder: (context, error, stackTrace) {
                                      return const Center(child: Text('Gagal memuat bukti'));
                                    },
                                  );
                                }

                                // Non-image file (PDF, DOC, etc.) — show a file tile with icon and filename
                                final displayName = (local ?? url ?? '').split('/').last;
                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  color: Colors.grey[100],
                                  child: Row(
                                    children: [
                                      const Icon(Icons.insert_drive_file, size: 48, color: Colors.grey),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          displayName.isNotEmpty ? displayName : 'Bukti',
                                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                  ),
                                );
                              }),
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

  // Format duration from Duration object (computed from startTime/endTime)
  String _formatDuration(Duration d) {
    final totalSeconds = d.inSeconds;
    if (totalSeconds <= 0) return '< 1 Menit';
    final hours = totalSeconds ~/ 3600;
    final mins = (totalSeconds % 3600) ~/ 60;
    final secs = totalSeconds % 60;
    if (hours > 0 && mins > 0) {
      return '$hours jam $mins menit';
    } else if (hours > 0) {
      return '$hours jam';
    } else if (mins > 0) {
      return '$mins menit';
    } else {
      return '$secs detik';
    }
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


  // Helper: detect if the evidence is a PDF by extension or by URL
  static bool _isPdfEvidence(String? localPath, String? url) {
    final pdfExtensions = ['.pdf'];
    if (localPath != null) {
      final lower = localPath.toLowerCase();
      return pdfExtensions.any((ext) => lower.endsWith(ext));
    }
    if (url != null) {
      final lower = url.toLowerCase();
      return pdfExtensions.any((ext) => lower.endsWith(ext));
    }
    return false;
  }

  // Helper: detect if the evidence is an image by extension
  static bool _isImageEvidence(String? path) {
    if (path == null) return false;
    final lower = path.toLowerCase();
    return lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.gif') || lower.endsWith('.webp') || lower.endsWith('.bmp');
  }
}
