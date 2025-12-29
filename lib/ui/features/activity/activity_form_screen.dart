import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../logic/activity_provider.dart';
import '../../../logic/auth_provider.dart';
import '../../shared/inputs/custom_text_field.dart';

// Verification Status Enum
enum VerificationStatus {
  pending,    // Waiting for verification
  approved,   // Verified and approved
  rejected,   // Rejected by verifier
  revision,   // Needs revision
}

class ActivityFormScreen extends StatefulWidget {
  final String? activityId; // If null, we are STARTING. If exists, we are FINISHING.
  final VerificationStatus? initialStatus; // Initial verification status
  final bool isVerificatorMode; // NEW: If true, show verification actions instead of regular form

  const ActivityFormScreen({
    super.key,
    this.activityId,
    this.initialStatus,
    this.isVerificatorMode = false, // Default to regular employee mode
  });

  @override
  State<ActivityFormScreen> createState() => _ActivityFormScreenState();
}

class _ActivityFormScreenState extends State<ActivityFormScreen> {
  // Clock-In fields
  final _titleController = TextEditingController();
  final _workPlanController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _notesController = TextEditingController();

  // Clock-Out fields
  final _clockOutNotesController = TextEditingController();
  File? _evidenceFile;
  bool _isSubmitting = false;

  // Verification state
  VerificationStatus _verificationStatus = VerificationStatus.pending;
  final _verificationNotesController = TextEditingController();

  late bool _isClockOut;

  @override
  void initState() {
    super.initState();
    _isClockOut = widget.activityId != null;
    _verificationStatus = widget.initialStatus ?? VerificationStatus.pending;

    // Load workplans for the current user
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final authProvider = context.read<AuthProvider>();
      final activityProvider = context.read<ActivityProvider>();
      final userId = authProvider.userId;

      if (userId != null && !_isClockOut) {
        activityProvider.loadWorkPlans(userId: userId);
        print('DEBUG: Loading workplans for userId: $userId');
      }
    });
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1920,
      maxHeight: 1080,
    );
    if (picked != null) {
      setState(() {
        _evidenceFile = File(picked.path);
      });
    }
  }

  Future<void> _handleSubmit() async {
    final provider = context.read<ActivityProvider>();

    setState(() => _isSubmitting = true);

    try {
      if (!_isClockOut) {
        // CLOCK IN
        // Validate: title, workplan ID (from dropdown), and activity description
        if (_titleController.text.trim().isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Masukkan judul aktivitas')),
          );
          return;
        }

        if (_descriptionController.text.trim().isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Pilih Rencana Hasil Kerja terlebih dahulu')),
          );
          return;
        }

        if (_workPlanController.text.trim().isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Masukkan deskripsi aktivitas')),
          );
          return;
        }

        await provider.clockIn(
          title: _titleController.text.trim(),
          workPlanId: _descriptionController.text.trim(), // Workplan ID from dropdown
          description: _workPlanController.text.trim(), // Activity description
          notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        );

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Clock-in berhasil')),
        );
      } else {
        // CLOCK OUT
        final activity = provider.getActivityById(widget.activityId!);
        if (activity == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Aktivitas tidak ditemukan')),
          );
          return;
        }

        await provider.clockOut(
          widget.activityId!,
          notes: _clockOutNotesController.text.trim().isEmpty ? null : _clockOutNotesController.text.trim(),
        );

        if (_evidenceFile != null) {
          await provider.uploadEvidence(widget.activityId!, _evidenceFile!);
        }

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Aktivitas diselesaikan')),
        );
      }

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal: $e')),
      );
    } finally {
      setState(() => _isSubmitting = false);
    }
  }

  // NEW: Handle verification approval
  Future<void> _handleApprove() async {
    setState(() => _isSubmitting = true);

    try {
      final provider = context.read<ActivityProvider>();
      if (widget.activityId == null) throw Exception('Activity ID missing');

      final success = await provider.approveActivityAsValidator(widget.activityId!, reason: _verificationNotesController.text.trim().isEmpty ? null : _verificationNotesController.text.trim());
      if (!mounted) return;
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Aktivitas disetujui'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menyetujui aktivitas')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyetujui: $e')),
      );
    } finally {
      setState(() => _isSubmitting = false);
    }
  }

  // NEW: Handle verification rejection
  Future<void> _handleReject() async {
    if (_verificationNotesController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Catatan penolakan wajib diisi')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final provider = context.read<ActivityProvider>();
      if (widget.activityId == null) throw Exception('Activity ID missing');

      final success = await provider.rejectActivityAsValidator(widget.activityId!, reason: _verificationNotesController.text.trim());
      if (!mounted) return;
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Aktivitas ditolak'),
            backgroundColor: Colors.red,
          ),
        );
        Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menolak aktivitas')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menolak: $e')),
      );
    } finally {
      setState(() => _isSubmitting = false);
    }
  }

  // Helper method to get status color
  Color _getStatusColor(VerificationStatus status) {
    switch (status) {
      case VerificationStatus.approved:
        return AppColors.green;
      case VerificationStatus.rejected:
        return Colors.red;
      case VerificationStatus.revision:
        return Colors.orange;
      case VerificationStatus.pending:
      default:
        return Colors.grey;
    }
  }

  // Helper method to get status icon
  IconData _getStatusIcon(VerificationStatus status) {
    switch (status) {
      case VerificationStatus.approved:
        return Icons.check_circle;
      case VerificationStatus.rejected:
        return Icons.cancel;
      case VerificationStatus.revision:
        return Icons.edit;
      case VerificationStatus.pending:
      default:
        return Icons.schedule;
    }
  }

  // Helper method to get status label
  String _getStatusLabel(VerificationStatus status) {
    switch (status) {
      case VerificationStatus.approved:
        return 'Disetujui';
      case VerificationStatus.rejected:
        return 'Ditolak';
      case VerificationStatus.revision:
        return 'Perlu Revisi';
      case VerificationStatus.pending:
      default:
        return 'Menunggu Verifikasi';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(
          widget.isVerificatorMode
              ? 'Verifikasi Aktivitas'
              : (_isClockOut ? 'Selesaikan Aktivitas' : 'Mulai Aktivitas'),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: AppColors.textDark,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: widget.isVerificatorMode
            ? _buildVerificationForm()
            : (_isClockOut ? _buildClockOutForm() : _buildClockInForm()),
      ),
    );
  }

  // CLOCK IN FORM
  Widget _buildClockInForm() {
    final provider = context.watch<ActivityProvider>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Input Data Aktivitas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 20),
        // Title Field
        CustomTextField(
          label: 'Judul Aktivitas',
          hint: 'Masukkan judul aktivitas (misal: Clock In)',
          controller: _titleController,
        ),
        const SizedBox(height: 16),
        // Workplan Dropdown (Rencana Hasil Kerja)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Rencana Hasil Kerja',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey[300]!),
                borderRadius: BorderRadius.circular(8),
              ),
              child: provider.isWorkplansLoading
                  ? Container(
                      padding: const EdgeInsets.all(16),
                      child: const Row(
                        children: [
                          SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 12),
                          Text('Memuat rencana kerja...'),
                        ],
                      ),
                    )
                  : provider.workplans.isEmpty
                      ? Container(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.info_outline, color: Colors.orange, size: 20),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Tidak ada rencana hasil kerja tersedia',
                                      style: TextStyle(color: Colors.orange, fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Silakan hubungi admin untuk membuat work plan terlebih dahulu.',
                                style: TextStyle(fontSize: 11, color: Colors.grey),
                              ),
                              const SizedBox(height: 12),
                              TextButton.icon(
                                onPressed: () {
                                  final authProvider = context.read<AuthProvider>();
                                  final userId = authProvider.userId;
                                  if (userId != null) {
                                    provider.loadWorkPlans(userId: userId);
                                  }
                                },
                                icon: const Icon(Icons.refresh, size: 16),
                                label: const Text('Muat Ulang'),
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(0, 30),
                                ),
                              ),
                            ],
                          ),
                        )
                      : DropdownButton<String>(
                          value: _descriptionController.text.isEmpty ? null : _descriptionController.text,
                          hint: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12),
                            child: Text('Pilih Rencana Hasil Kerja'),
                          ),
                          isExpanded: true,
                          underline: const SizedBox(),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _descriptionController.text = value);
                            }
                          },
                          items: provider.workplans
                              .map((wp) => DropdownMenuItem<String>(
                                    value: wp.id,
                                    child: Text(wp.workPlan),
                                  ))
                              .toList(),
                        ),
            ),
            if (provider.workplansError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Error: ${provider.workplansError}',
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ),
            if (!provider.isWorkplansLoading && provider.workplans.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${provider.workplans.length} rencana kerja tersedia',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        CustomTextField(
          label: 'Deskripsi Aktivitas',
          hint: 'Jelaskan aktivitas yang akan dilakukan',
          controller: _workPlanController,
          maxLines: 3,
        ),
        const SizedBox(height: 12),
        CustomTextField(
          label: 'Catatan (Opsional)',
          hint: 'Tambahkan catatan jika diperlukan',
          controller: _notesController,
          maxLines: 2,
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isSubmitting ? null : _handleSubmit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Mulai', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  // VERIFICATION FORM (for verificators)
  Widget _buildVerificationForm() {
    final provider = context.read<ActivityProvider>();
    final activity = widget.activityId != null
        ? provider.getActivityById(widget.activityId!)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Verifikasi Aktivitas',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 20),

        // Activity Details Card
        if (activity != null) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDetailRow('Aktivitas', activity.title),
                const Divider(height: 20),
                _buildDetailRow('Deskripsi', activity.description),
                const Divider(height: 20),
                _buildDetailRow('Mulai', activity.startTime.toString().substring(0, 16)),
                if (activity.endTime != null) ...[
                  const Divider(height: 20),
                  _buildDetailRow('Selesai', activity.endTime!.toString().substring(0, 16)),
                ],
                if (activity.location != null && activity.location!.isNotEmpty) ...[
                  const Divider(height: 20),
                  _buildDetailRow('Lokasi', activity.location!),
                ],
                if (activity.evidencePath != null && activity.evidencePath!.isNotEmpty) ...[
                  const Divider(height: 20),
                  const Text(
                    'Bukti Dukung:',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(activity.evidencePath!),
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        height: 150,
                        color: Colors.grey[300],
                        child: const Center(
                          child: Icon(Icons.image_not_supported, size: 48),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],

        // Verification Notes Input
        CustomTextField(
          label: 'Catatan Verifikasi',
          hint: 'Tambahkan catatan (wajib jika menolak)',
          controller: _verificationNotesController,
          maxLines: 4,
        ),
        const SizedBox(height: 24),

        // Action Buttons
        Row(
          children: [
            // Approve Button
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _handleApprove,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: _isSubmitting
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle, size: 20),
                label: const Text(
                  'Terima',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Reject Button
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _handleReject,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: _isSubmitting
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cancel, size: 20),
                label: const Text(
                  'Tolak',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // Helper to build detail rows
  Widget _buildDetailRow(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.grey,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  // CLOCK OUT FORM
  Widget _buildClockOutForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Selesaikan Aktivitas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 20),

        // Verification Status Section
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _getStatusColor(_verificationStatus).withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _getStatusColor(_verificationStatus),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                _getStatusIcon(_verificationStatus),
                color: _getStatusColor(_verificationStatus),
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Status Verifikasi',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _getStatusLabel(_verificationStatus),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: _getStatusColor(_verificationStatus),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Verification Notes (if any)
        if (_verificationStatus == VerificationStatus.rejected ||
            _verificationStatus == VerificationStatus.revision) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline, size: 16, color: Colors.grey[700]),
                    const SizedBox(width: 8),
                    Text(
                      'Catatan Verifikator',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[700],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _verificationNotesController.text.isEmpty
                      ? 'Tidak ada catatan dari verifikator'
                      : _verificationNotesController.text,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey[800],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        CustomTextField(
          label: 'Catatan (Opsional)',
          hint: 'Tambahkan catatan hasil pekerjaan',
          controller: _clockOutNotesController,
          maxLines: 3,
        ),
        const SizedBox(height: 20),
        const Text('Bukti Dukung (Opsional)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () => _pickImage(ImageSource.camera),
              icon: const Icon(Icons.camera_alt),
              label: const Text('Kamera'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => _pickImage(ImageSource.gallery),
              icon: const Icon(Icons.photo_library),
              label: const Text('Galeri'),
            ),
          ],
        ),
        if (_evidenceFile != null) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(_evidenceFile!, height: 150, width: double.infinity, fit: BoxFit.cover),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  _evidenceFile!.path.split('/').last,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() => _evidenceFile = null),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isSubmitting ? null : _handleSubmit,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red[600],
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Selesaikan', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }
}

