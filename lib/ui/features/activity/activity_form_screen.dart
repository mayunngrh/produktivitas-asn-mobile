import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/validator_activity_model.dart';
import '../../../logic/activity_provider.dart';
import '../../../logic/auth_provider.dart';
import '../../shared/inputs/custom_text_field.dart';
import '../../../core/services/notification_service.dart';
import '../../../data/models/activity_model.dart';
import 'widgets/shift_type_selector.dart';
import '../verification/verification_form_screen.dart' show EvidenceViewer, ActivityLocationRow;

// Verification Status Enum
enum VerificationStatus {
  pending,    // Waiting for verification
  approved,   // Verified and approved
  rejected,   // Rejected by verifier
  revision,   // Needs revision
}

class ActivityFormScreen extends StatefulWidget {
  final ShiftType? scheduledShift;
  final bool isLateCompletion;
  final String? activityId; // If null, we are STARTING. If exists, we are FINISHING.
  final VerificationStatus? initialStatus; // Initial verification status
  final bool isVerificatorMode; // If true, show verification actions instead of regular form
  final bool bypassVerificationState; // allow bypassing server state checks for verification
  final bool isEditMode; // If true, open the screen to edit an existing activity
  final bool readOnly; // If true, render edit form as read-only (no save/delete)

  const ActivityFormScreen({
    super.key,
    this.activityId,
    this.scheduledShift,
    this.isLateCompletion = false,
    this.initialStatus,
    this.isVerificatorMode = false, // Default to regular employee mode
    this.bypassVerificationState = false, // Default: do not bypass
    this.isEditMode = false,
    this.readOnly = false,
  });

  @override
  State<ActivityFormScreen> createState() => _ActivityFormScreenState();
}

class _ActivityFormScreenState extends State<ActivityFormScreen> {
  late ShiftType _shiftType = widget.scheduledShift ?? ShiftType.reguler;
  final _lateReasonController = TextEditingController();
  late bool _isLateCompletion = widget.isLateCompletion;

  // Clock-In fields
  final _titleController = TextEditingController();
  final _workPlanController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _notesController = TextEditingController();

  // Clock-Out fields
  final _clockOutNotesController = TextEditingController();
  File? _evidenceFile;
  bool _isSubmitting = false;
  bool _isLoadingActivity = false;
  // When true, after finishing we show the edit/detail view inside the same screen
  bool _showDetail = false;
  // Force read-only mode for the form even if widget.readOnly is false
  bool _forceReadOnly = false;
  bool _isLoadingRejectionReason = false;

  // Cache enriched activity with rejection reason
  ActivityModel? _enrichedActivity;

  Future<ActivityModel?> _ensureRejectionReasonLoaded(
      ActivityProvider provider,
      ActivityModel? activity,
      ) async {
    if (activity == null) return null;
    if (widget.activityId == null) return activity;

    final needsReason = (activity.status == ActivityStatus.rejected ||
        activity.status == ActivityStatus.cancelled) &&
        (activity.rejectionReason == null ||
            activity.rejectionReason!.trim().isEmpty);

    if (!needsReason) {
      print('DEBUG _ensureRejectionReasonLoaded: No need to fetch reason (status=${activity.status}, reason="${activity.rejectionReason}")');
      setState(() => _enrichedActivity = activity);
      return activity;
    }

    if (_isLoadingRejectionReason) {
      print('DEBUG _ensureRejectionReasonLoaded: Already loading, skipping');
      return activity;
    }

    print('DEBUG _ensureRejectionReasonLoaded: Starting fetch for activityId=${widget.activityId}');
    setState(() => _isLoadingRejectionReason = true);

    try {
      final refreshed = await provider.getActivity(widget.activityId!);
      print('DEBUG _ensureRejectionReasonLoaded: Got refreshed activity id=${refreshed?.id}, reason="${refreshed?.rejectionReason}"');

      if (!mounted) return refreshed ?? activity;

      final resolved = refreshed ?? activity;
      _setVerificationFromActivity(resolved);

      setState(() {
        _isLoadingRejectionReason = false;
        _enrichedActivity = resolved;
      });

      print('DEBUG _ensureRejectionReasonLoaded: Saved to _enrichedActivity, id=${_enrichedActivity?.id}');
      return resolved;
    } catch (e) {
      print('DEBUG _ensureRejectionReasonLoaded error: $e');
      if (mounted) {
        setState(() {
          _isLoadingRejectionReason = false;
          _enrichedActivity = activity;
        });
      }
      return activity;
    }
  }

  // Verification state
  VerificationStatus _verificationStatus = VerificationStatus.pending;
  final _verificationNotesController = TextEditingController();

  late bool _isClockOut;

  // Map verification data from activity (if present) into local _verificationStatus and notes
  void _setVerificationFromActivity(ActivityModel? activity) {
    if (activity == null) return;
    try {
      // If activity is a ValidatorActivityModel it may contain a verificationStatus map
      if (activity is ValidatorActivityModel && activity.verificationStatus != null) {
        final vs = activity.verificationStatus!;
        final statusStr = vs['status']?.toString().toLowerCase() ?? '';
        if (statusStr.contains('approved') || statusStr.contains('done')) {
          _verificationStatus = VerificationStatus.approved;
        } else if (statusStr.contains('rejected')) {
          _verificationStatus = VerificationStatus.rejected;
        } else if (statusStr.contains('revision')) {
          _verificationStatus = VerificationStatus.revision;
        } else {
          _verificationStatus = VerificationStatus.pending;
        }

        _verificationNotesController.text = vs['reason']?.toString() ?? '';
        print('DEBUG _setVerificationFromActivity: Loaded reason from ValidatorActivityModel: ${_verificationNotesController.text}');
      } else {
        // Check activity status and populate rejection reason if present
        if (activity.status == ActivityStatus.rejected || activity.status == ActivityStatus.cancelled) {
          // Set verification status based on activity status
          _verificationStatus = activity.status == ActivityStatus.rejected
              ? VerificationStatus.rejected
              : VerificationStatus.revision;
          // Populate the verification notes with rejection reason if available
          if (activity.rejectionReason != null && activity.rejectionReason!.isNotEmpty) {
            _verificationNotesController.text = activity.rejectionReason!;
            print('DEBUG _setVerificationFromActivity: Loaded rejection reason: ${activity.rejectionReason}');
          } else {
            print('DEBUG _setVerificationFromActivity: No rejection reason found for rejected/cancelled activity');
          }
        } else if (activity.status == ActivityStatus.done) {
          _verificationStatus = VerificationStatus.approved;
        } else if (activity.status == ActivityStatus.inVerification) {
          _verificationStatus = VerificationStatus.pending;
        }
        print('DEBUG _setVerificationFromActivity: Activity status: ${activity.status}, verification status: $_verificationStatus');
      }
    } catch (e) {
      // Ignore mapping errors
      print('DEBUG _setVerificationFromActivity error: $e');
    }
  }

    @override
    void initState() {
    super.initState();
    _isClockOut = widget.activityId != null;
    _verificationStatus = widget.initialStatus ?? VerificationStatus.pending;

    // If an activityId is present (either edit or clock-out), load it to prefill fields
    if (widget.activityId != null) {
      _isLoadingActivity = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final provider = context.read<ActivityProvider>();

        ActivityModel? activity = provider.getActivityById(widget.activityId!);
        if ((widget.readOnly || widget.isEditMode) && activity?.status != ActivityStatus.inProgress) {
          activity = await provider.getActivity(widget.activityId!) ?? activity;
        }

        // If we found a local placeholder and it's not a UUID, attempt to ensure it has a server id
        activity ??= await provider.getActivity(widget.activityId!);
        if (activity != null && !widget.isEditMode && !widget.readOnly && !widget.isVerificatorMode) {
          try {
            final timing = await provider.getActivityScheduleContext(activity.serverId ?? activity.id);
            if (mounted) setState(() => _isLateCompletion = timing['isLate'] == true);
          } catch (_) {
            // The form checks again before submitting the activity.
          }
        }


        // If activity exists but the id looks like a local placeholder, try to create on server and update
        if (activity != null && !provider.looksLikeUuid(activity.id)) {
          final created = await provider.ensureServerIdForActivity(activity.id);
          if (created != null) {
            activity = created;
          }
        }

        // NEW: paksa refresh reason dari endpoint dedicated jika status ditolak/cancelled namun reason kosong
        activity = await _ensureRejectionReasonLoaded(provider, activity);


        if (activity != null) {
          _titleController.text = activity.title;
          // NOTE: _descriptionController used for workPlanId in this form
          _descriptionController.text = activity.workPlanId ?? '';
          _workPlanController.text = activity.description;
          _notesController.text = activity.notes ?? '';
          // Prefill clock-out notes with existing notes if any
          _clockOutNotesController.text = activity.notes ?? '';
          // Map verification info if present
          _setVerificationFromActivity(activity);
        }
        setState(() => _isLoadingActivity = false);
      });
    }

    // Load workplans for the current user and listen for provider changes so UI updates when workplans arrive
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final authProvider = context.read<AuthProvider>();
      final activityProvider = context.read<ActivityProvider>();
      final userId = authProvider.userId;

      // Always attempt to load workplans so the RHK label can be shown in clock-out/edit views.
      // Prefer user-scoped endpoint when userId is available; otherwise load all workplans.
      if (userId != null) {
        activityProvider.loadWorkPlans(userId: userId);
        print('DEBUG: Loading workplans for userId: $userId (editMode=${widget.isEditMode}, isClockOut=$_isClockOut)');
      } else {
        // Try to load generic workplans when userId isn't available yet (helps in some startup flows)
        activityProvider.loadWorkPlans();
        print('DEBUG: Loading general workplans (no userId) (editMode=${widget.isEditMode}, isClockOut=$_isClockOut)');
      }

      // Add a listener to the provider to rebuild this screen when workplans load or change.
      // This is defensive: some flows call loadWorkPlans from elsewhere and we want the label to update.
      activityProvider.addListener(_onProviderChanged);
    });
    }

  void _onProviderChanged() {
    if (!mounted) return;
    // Rebuild so widgets using provider data (workplan name) update automatically
    setState(() {});
  }

  @override
  void dispose() {
    _lateReasonController.dispose();
    // Remove provider listener and dispose controllers
    try {
      context.read<ActivityProvider>().removeListener(_onProviderChanged);
    } catch (_) {}
    _titleController.dispose();
    _workPlanController.dispose();
    _descriptionController.dispose();
    _notesController.dispose();
    _clockOutNotesController.dispose();
    _verificationNotesController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: source);
    if (picked != null && mounted) {
      setState(() {
        _evidenceFile = File(picked.path);
      });
    }
  }

  Future<void> _pickDocument() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'doc', 'docx', 'xls', 'xlsx', 'jpg', 'jpeg', 'png'],
        withData: false,
      );
      if (result == null || result.files.isEmpty) return;
      final path = result.files.first.path;
      if (path == null) return;
      setState(() {
        _evidenceFile = File(path);
      });
    } catch (e) {
      NotificationService.showError('Gagal memilih file: $e');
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
          NotificationService.showError('Masukkan judul aktivitas');
          return;
        }

        if (_descriptionController.text.trim().isEmpty) {
          NotificationService.showError('Pilih Rencana Hasil Kerja terlebih dahulu');
          return;
        }

        if (_workPlanController.text.trim().isEmpty) {
          NotificationService.showError('Masukkan deskripsi aktivitas');
          return;
        }

        final newActivity = await provider.clockIn(
          shiftType: _shiftType.apiValue,
          title: _titleController.text.trim(),
          workPlanId: _descriptionController.text.trim(), // Workplan ID from dropdown
          description: _workPlanController.text.trim(), // Activity description
          notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        );

        if (!mounted) return;
        if (newActivity == null) {
          NotificationService.showError(provider.error ?? 'Gagal memulai aktivitas');
          return;
        }

        NotificationService.showSuccess('Clock-in berhasil');
      } else {
        // CLOCK OUT
        final activity = provider.getActivityById(widget.activityId!);
        if (activity == null) {
          NotificationService.showError('Aktivitas tidak ditemukan');
          return;
        }

        final completion = await provider.getActivityScheduleContext(activity.serverId ?? activity.id);
        if (!mounted) return;
        if (completion['canFinish'] != true) {
          NotificationService.showError(completion['message'] as String? ?? 'Aktivitas belum bisa diselesaikan.');
          return;
        }
        final late = completion['isLate'] == true;
        setState(() => _isLateCompletion = late);
        final lateReason = _lateReasonController.text.trim();
        if (late && lateReason.isEmpty) {
          NotificationService.showError('Isi alasan keterlambatan.');
          return;
        }

        // Enforce mandatory evidence: either a newly selected file or existing evidence on the activity
        final hasExistingEvidence = (activity.evidenceUrl != null && activity.evidenceUrl!.isNotEmpty) || (activity.evidencePath != null && activity.evidencePath!.isNotEmpty);
        if (_evidenceFile == null && !hasExistingEvidence) {
          // No evidence provided — block clock-out
          NotificationService.showError('Unggah bukti terlebih dahulu sebelum menyelesaikan aktivitas');
          setState(() => _isSubmitting = false);
          return;
        }

        if (completion['isNextShift'] == true) {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Selesaikan aktivitas?'),
              content: const Text(
                'Aktivitas ini akan tercatat sebagai TERLAMBAT. '
                'Alasan keterlambatan akan dikirim bersama aktivitas.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Batal'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Selesaikan'),
                ),
              ],
            ),
          );
          if (!mounted || confirmed != true) return;
        }

        // UPLOAD EVIDENCE FIRST (before clocking out) - only upload if user selected a new file
        if (_evidenceFile != null) {
          try {
            print('DEBUG _handleSubmit: Uploading evidence BEFORE clock-out');
            final uploaded = await provider.uploadEvidence(widget.activityId!, _evidenceFile!);
            if (!mounted) return;
            if (uploaded == null) {
              NotificationService.showError(provider.error ?? 'Gagal mengunggah bukti dukung');
              return;
            }
            print('DEBUG _handleSubmit: Evidence uploaded successfully');
          } catch (e) {
            print('DEBUG _handleSubmit: Evidence upload failed: $e');
            NotificationService.showError('Gagal mengunggah bukti: $e');
            setState(() => _isSubmitting = false);
            return;
          }
        }

        final finished = await provider.clockOut(
          widget.activityId!,
          lateReason: late ? lateReason : null,
          notes: _clockOutNotesController.text.trim().isEmpty ? null : _clockOutNotesController.text.trim(),
        );
        if (!mounted) return;
        if (finished == null || finished.status == ActivityStatus.cancelled) {
          NotificationService.showError(
            finished?.rejectionReason ?? provider.error ?? 'Gagal menyelesaikan aktivitas',
          );
          return;
        }
        NotificationService.showSuccess('Aktivitas diselesaikan');

        // Do not pop: show the activity detail in the same form with verification status
        // Refresh the activity from server/provider to get verification payload
        final updated = await provider.getActivity(widget.activityId!);
        if (!mounted) return;
        _setVerificationFromActivity(updated ?? finished);
        setState(() {
          _enrichedActivity = updated ?? finished;
          _showDetail = true;
          _forceReadOnly = true; // ensure the displayed form is read-only
          _isClockOut = false; // switch from clock-out mode to edit/detail mode
        });
        return; // stop further navigation
      }

      if (!mounted) return;
      // If we already switched to detail view, don't pop here
      if (!_showDetail) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      NotificationService.showError('Gagal: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // NEW: Handle verification approval
  Future<void> _handleApprove() async {
    setState(() => _isSubmitting = true);

    try {
      final provider = context.read<ActivityProvider>();
      if (widget.activityId == null) throw Exception('Activity ID missing');

      final success = await provider.approveActivityAsValidator(
        widget.activityId!,
        reason: _verificationNotesController.text.trim().isEmpty ? null : _verificationNotesController.text.trim(),
      );
      if (!mounted) return;
      if (success) {
        NotificationService.showSuccess('Aktivitas disetujui');
        Navigator.pop(context, true);
      } else if (widget.bypassVerificationState) {
        // Bypass: Optimistically update UI
        setState(() => _verificationStatus = VerificationStatus.approved);
        NotificationService.showSuccess('Aktivitas disetujui (bypass)');
        Navigator.pop(context, true);
      } else {
        NotificationService.showError('Gagal menyetujui aktivitas');
      }
    } catch (e) {
      if (!mounted) return;
      if (widget.bypassVerificationState) {
        setState(() => _verificationStatus = VerificationStatus.approved);
        NotificationService.showSuccess('Aktivitas disetujui (bypass): $e');
        Navigator.pop(context, true);
      } else {
        NotificationService.showError('Gagal menyetujui: $e');
      }
    } finally {
      setState(() => _isSubmitting = false);
    }
  }

  // NEW: Handle verification rejection
  Future<void> _handleReject() async {
    if (_verificationNotesController.text.trim().isEmpty) {
      NotificationService.showError('Catatan penolakan wajib diisi');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final provider = context.read<ActivityProvider>();
      if (widget.activityId == null) throw Exception('Activity ID missing');

      final success = await provider.rejectActivityAsValidator(
        widget.activityId!,
        reason: _verificationNotesController.text.trim(),
      );
      if (!mounted) return;
      if (success) {
        NotificationService.showError('Aktivitas ditolak');
        Navigator.pop(context, true);
      } else if (widget.bypassVerificationState) {
        // Bypass: Optimistically update UI
        setState(() => _verificationStatus = VerificationStatus.rejected);
        NotificationService.showError('Aktivitas ditolak (bypass)');
        Navigator.pop(context, true);
      } else {
        NotificationService.showError('Gagal menolak aktivitas');
      }
    } catch (e) {
      if (!mounted) return;
      if (widget.bypassVerificationState) {
        setState(() => _verificationStatus = VerificationStatus.rejected);
        NotificationService.showError('Aktivitas ditolak (bypass): $e');
        Navigator.pop(context, true);
      } else {
        NotificationService.showError('Gagal menolak: $e');
      }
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
        return Colors.grey;
    }
    }

    // Map ActivityStatus to UI status for read-only/detail view
    Color _getActivityStatusColor(ActivityStatus status) {
      switch (status) {
        case ActivityStatus.inProgress:
          return Colors.orange;
        case ActivityStatus.inVerification:
          return Colors.blue;
        case ActivityStatus.done:
          return AppColors.green;
        case ActivityStatus.rejected:
          return Colors.red;
        case ActivityStatus.cancelled:
          return Colors.grey;
      }
    }

    IconData _getActivityStatusIcon(ActivityStatus status) {
      switch (status) {
        case ActivityStatus.inProgress:
          return Icons.timer;
        case ActivityStatus.inVerification:
          return Icons.hourglass_top;
        case ActivityStatus.done:
          return Icons.check_circle;
        case ActivityStatus.rejected:
          return Icons.cancel;
        case ActivityStatus.cancelled:
          return Icons.block;
      }
    }

    String _getActivityStatusLabel(ActivityStatus status) {
      switch (status) {
        case ActivityStatus.inProgress:
          return 'Berlangsung';
        case ActivityStatus.inVerification:
          return 'Dalam Verifikasi';
        case ActivityStatus.done:
          return 'Selesai';
        case ActivityStatus.rejected:
          return 'Dibatalkan';
        case ActivityStatus.cancelled:
          return 'Ditolak';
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
              : (widget.isEditMode
                  ? 'Aktivitas'
                  : (_isClockOut ? 'Selesaikan Aktivitas' : 'Mulai Aktivitas')),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: AppColors.textDark,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: widget.isVerificatorMode
            ? _buildVerificationForm()
            : (_showDetail || widget.isEditMode
                ? (_isLoadingActivity ? const Center(child: CircularProgressIndicator()) : _buildEditForm())
                : (_isClockOut ? _buildClockOutForm() : _buildClockInForm())),
      ),
    );
    }

  // EDIT FORM: Use same controllers as clock-in form to allow editing fields
  Widget _buildEditForm() {
     final provider = context.watch<ActivityProvider>();
     ActivityModel? editingActivity;

     // Prioritize enriched activity from state (has rejection reason)
     if (_enrichedActivity != null && _enrichedActivity!.id == widget.activityId) {
       editingActivity = _enrichedActivity;
       print('DEBUG _buildEditForm: Using enriched activity with reason="${editingActivity?.rejectionReason}"');
     } else if (widget.activityId != null) {
       // Fallback: Try to find activity in provider list by matching either local id or server id
       try {
         final found = provider.activities.firstWhere((a) => a.id == widget.activityId);
         editingActivity = found;
         print('DEBUG _buildEditForm: Using activity from provider list, reason="${found.rejectionReason}"');
       } catch (_) {
         editingActivity = null;
         print('DEBUG _buildEditForm: Activity not found in provider list');
       }
     }

     // Show activity status banner if editing an activity that isn't in-progress
     final showStatusBanner = editingActivity != null && editingActivity.status != ActivityStatus.inProgress;

     if (editingActivity != null &&
         widget.activityId != null &&
         !_isLoadingRejectionReason &&
         (editingActivity.status == ActivityStatus.rejected ||
             editingActivity.status == ActivityStatus.cancelled) &&
         (editingActivity.rejectionReason == null ||
             editingActivity.rejectionReason!.trim().isEmpty)) {
       WidgetsBinding.instance.addPostFrameCallback((_) async {
         if (!mounted) return;
         final refreshed = await _ensureRejectionReasonLoaded(provider, editingActivity);
         if (refreshed != null) {
           _setVerificationFromActivity(refreshed);
         }
       });
     }

     // Update the RHK label to fetch directly from the activity
    String? _workplanLabel;
    if (editingActivity != null && editingActivity.workPlanId != null) {
      // Try to resolve workplan name from provider; fall back to id if workplans have not been loaded yet
      final wp = provider.getWorkPlanById(editingActivity.workPlanId!);
      _workplanLabel = wp?.workPlan ?? editingActivity.workPlanId;
    } else {
      _workplanLabel = null;
    }

    // Determine if fields are editable: only when not forced read-only and status is inProgress
    final bool isEditable = !(widget.readOnly || _forceReadOnly) && (editingActivity == null || editingActivity.status == ActivityStatus.inProgress);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showStatusBanner) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _getActivityStatusColor(editingActivity.status).withAlpha((0.1 * 255).round()),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _getActivityStatusColor(editingActivity.status)),
            ),
            child: Row(
              children: [
                Icon(_getActivityStatusIcon(editingActivity.status), color: _getActivityStatusColor(editingActivity.status)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _getActivityStatusLabel(editingActivity.status),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: _getActivityStatusColor(editingActivity.status),
                        ),
                      ),
                      if (editingActivity.status == ActivityStatus.inVerification)
                        Text('Aktivitas sedang menunggu verifikasi', style: TextStyle(color: _getActivityStatusColor(editingActivity.status))),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        // Display rejection/cancellation reason in a separate prominent card
        if (editingActivity != null &&
            (editingActivity.status == ActivityStatus.rejected ||
                editingActivity.status == ActivityStatus.cancelled)) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.red[50],
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.red[300]!, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.error_outline, color: Colors.red[700], size: 20),
                    const SizedBox(width: 8),
                    Text(
                      editingActivity.status == ActivityStatus.rejected
                          ? 'Alasan Penolakan' : 'Alasan Tolak',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.red[700],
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
                          (editingActivity.rejectionReason != null &&
                                  editingActivity.rejectionReason!.trim().isNotEmpty)
                              ? editingActivity.rejectionReason!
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
          const SizedBox(height: 16),
        ],
        const Text('Aktivitas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 20),
        // Title Field
        CustomTextField(
          label: 'Judul Aktivitas',
          hint: 'Masukkan judul aktivitas',
          controller: _titleController,
          readOnly: !isEditable,
        ),
        const SizedBox(height: 16),
        // Read-only RHK label (shows workplan name when available)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Rencana Hasil Kerja',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                border: Border.all(color: Colors.grey[300]!),
                borderRadius: BorderRadius.circular(8),
              ),
              child: provider.isWorkplansLoading
                  ? Row(
                      children: const [
                        SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        SizedBox(width: 12),
                        Text('Memuat RHK...', style: TextStyle(color: Colors.grey)),
                      ],
                    )
                  : Text(
                      _workplanLabel ?? (_descriptionController.text.isEmpty ? '-' : _descriptionController.text),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
            ),
            const SizedBox(height: 16),
          ],
        ),
        CustomTextField(
          label: 'Deskripsi Aktivitas',
          hint: 'Jelaskan aktivitas',
          controller: _workPlanController,
          maxLines: 3,
          readOnly: !isEditable,
        ),
        const SizedBox(height: 12),
        CustomTextField(
          label: 'Catatan (Opsional)',
          hint: 'Tambahkan catatan jika diperlukan',
          controller: _notesController,
          maxLines: 2,
          readOnly: !isEditable,
        ),
        const SizedBox(height: 16),
        if (!isEditable && editingActivity != null) ...[
          ..._buildCompletedActivityDetails(editingActivity),
          const SizedBox(height: 16),
        ],
        // Show a Close button when not editable; otherwise show Save and optional Delete
        if (!isEditable) ...[
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Tutup'),
            ),
          ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: _isSubmitting
                      ? null
                      : () async {
                          setState(() => _isSubmitting = true);
                          try {
                            if (widget.activityId == null) throw Exception('Activity ID missing');

                            final updates = <String, dynamic>{
                              'title': _titleController.text.trim(),
                              'workPlanId': _descriptionController.text.trim(),
                              'description': _workPlanController.text.trim(),
                              'notes': _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
                            };

                            final updated = await (provider as dynamic).updateActivity(widget.activityId!, updates);
                            if (updated != null) {
                              NotificationService.showSuccess('Aktivitas diperbarui');
                              if (!mounted) return;
                              Navigator.pop(context, true);
                            } else {
                              NotificationService.showError(provider.error ?? 'Gagal memperbarui aktivitas');
                            }
                          } catch (e) {
                            NotificationService.showError('Gagal: $e');
                          } finally {
                            setState(() => _isSubmitting = false);
                          }
                        },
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
                      : const Text('Simpan', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 12),
              if (editingActivity != null && editingActivity.status == ActivityStatus.inProgress)
                OutlinedButton(
                  onPressed: _isSubmitting
                      ? null
                      : () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('Hapus Aktivitas'),
                              content: const Text('Apakah Anda yakin ingin menghapus aktivitas ini?'),
                              actions: [
                                TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Batal')),
                                ElevatedButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Hapus')),
                              ],
                            ),
                          );
                          if (confirmed != true) return;
                          setState(() => _isSubmitting = true);
                          final success = await (provider as dynamic).deleteActivity(widget.activityId!);
                          setState(() => _isSubmitting = false);
                          if (success) {
                            NotificationService.showSuccess('Aktivitas dihapus');
                            if (!mounted) return;
                            Navigator.pop(context, true);
                          } else {
                            NotificationService.showError(provider.error ?? 'Gagal menghapus aktivitas');
                          }
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('Hapus', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        ],
      ],
    );
  }

  List<Widget> _buildCompletedActivityDetails(ActivityModel activity) {
    final start = activity.startTime;
    final end = activity.endTime;
    final startText = DateFormat('dd MMM yyyy, HH:mm').format(start);
    final sameDay = end != null && start.year == end.year &&
        start.month == end.month && start.day == end.day;
    final time = end == null
        ? startText
        : '$startText - ${DateFormat(sameDay ? 'HH:mm' : 'dd MMM yyyy, HH:mm').format(end)}';
    final elapsed = end?.difference(start);
    final minutes = elapsed != null && !elapsed.isNegative
        ? elapsed.inMinutes
        : activity.duration;
    final duration = minutes == null
        ? '—'
        : minutes >= 60 && minutes % 60 == 0
            ? '${minutes ~/ 60} jam'
            : minutes >= 60
                ? '${minutes ~/ 60} jam ${minutes % 60} menit'
                : '$minutes menit';
    final source = activity.evidenceUrl?.trim().isNotEmpty == true
        ? activity.evidenceUrl
        : activity.evidencePath;

    Widget field(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(value),
          ),
        ],
      ),
    );

    return [
      field('Waktu Aktivitas', time),
      field(activity.lateReason == null ? 'Durasi' : 'Selang waktu sampai diselesaikan', duration),
      if (activity.lateReason?.trim().isNotEmpty == true)
        field('Terlambat · Alasan keterlambatan', activity.lateReason!),
      ActivityLocationRow(location: activity.location),
      if (activity.verifiedAt != null) ...[
        const SizedBox(height: 12),
        field('Diverifikasi pada', DateFormat('dd MMM yyyy, HH:mm').format(activity.verifiedAt!)),
      ],
      if (source != null && source.isNotEmpty) ...[
        const SizedBox(height: 12),
        const Text('Bukti Dukung', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.insert_drive_file_outlined),
          title: Text(Uri.tryParse(source)?.pathSegments.lastOrNull ?? source, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => EvidenceViewer(source: source),
          )),
        ),
      ],
    ];
  }

  // CLOCK IN FORM
  Widget _buildClockInForm() {
    final provider = context.watch<ActivityProvider>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Input Data Aktivitas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 20),
        if (widget.scheduledShift == null) ShiftTypeSelector(
          value: _shiftType,
          onChanged: _isSubmitting ? null : (shift) => setState(() => _shiftType = shift),
        ),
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
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            InkWell(
                              onTap: () async {
                                final selected = await showModalBottomSheet<String>(
                                  context: context,
                                  shape: const RoundedRectangleBorder(
                                    borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                                  ),
                                  builder: (context) => ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxHeight: MediaQuery.of(context).size.height * 0.6,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.all(16),
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              const Text(
                                                'Pilih Rencana Hasil Kerja',
                                                style: TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              IconButton(
                                                icon: const Icon(Icons.close),
                                                onPressed: () => Navigator.pop(context),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const Divider(height: 1),
                                        Expanded(
                                          child: ListView.builder(
                                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                            itemCount: provider.workplans.length,
                                            itemBuilder: (context, index) {
                                              final wp = provider.workplans[index];
                                              final isSelected = wp.id == _descriptionController.text;
                                              return Column(
                                                children: [
                                                  InkWell(
                                                    onTap: () => Navigator.pop(context, wp.id),
                                                    child: Container(
                                                      width: double.infinity,
                                                      padding: const EdgeInsets.symmetric(
                                                        vertical: 12,
                                                        horizontal: 8,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: isSelected
                                                            ? AppColors.primary.withAlpha((0.1 * 255).round())
                                                            : Colors.transparent,
                                                        borderRadius: BorderRadius.circular(8),
                                                      ),
                                                      child: Row(
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        children: [
                                                          Icon(
                                                            isSelected
                                                                ? Icons.check_circle
                                                                : Icons.circle_outlined,
                                                            color: isSelected
                                                                ? AppColors.primary
                                                                : Colors.grey,
                                                            size: 20,
                                                          ),
                                                          const SizedBox(width: 12),
                                                          Expanded(
                                                            child: Text(
                                                              wp.workPlan,
                                                              style: TextStyle(
                                                                fontSize: 14,
                                                                fontWeight: isSelected
                                                                    ? FontWeight.w600
                                                                    : FontWeight.normal,
                                                                color: isSelected
                                                                    ? AppColors.primary
                                                                    : AppColors.textDark,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                  if (index < provider.workplans.length - 1) ...[
                                                    const SizedBox(height: 8),
                                                    Divider(height: 1, color: Colors.grey[300]),
                                                    const SizedBox(height: 8),
                                                  ],
                                                ],
                                              );
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                                if (selected != null) {
                                  setState(() => _descriptionController.text = selected);
                                }
                              },
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                decoration: BoxDecoration(
                                  border: Border.all(color: Colors.grey[300]!),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _descriptionController.text.isEmpty
                                            ? 'Pilih Rencana Hasil Kerja'
                                            : (provider.getWorkPlanById(_descriptionController.text)?.workPlan ?? _descriptionController.text),
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: _descriptionController.text.isEmpty
                                              ? Colors.grey
                                              : AppColors.textDark,
                                        ),
                                      ),
                                    ),
                                    Icon(Icons.arrow_drop_down, color: Colors.grey[600]),
                                  ],
                                ),
                              ),
                            ),
                          ],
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
    final provider = context.watch<ActivityProvider>();
    final activity = widget.activityId != null
        ? provider.getActivityById(widget.activityId!)
        : null;

    // Determine if the activity is completed (done) or eligible for verification actions
    final bool isCompleted = activity != null && activity.status == ActivityStatus.done;
    final bool canAct = activity != null && activity.status == ActivityStatus.inVerification;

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
                    'Bukti Dukung*',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 8),
                  Builder(builder: (context) {
                    final local = activity.evidencePath!;
                    final lower = local.toLowerCase();
                    final isImage = lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png');
                    if (isImage) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(local),
                          height: 150,
                          width: double.infinity,
                          fit: BoxFit.contain,
                          cacheWidth: 400,
                          errorBuilder: (_, __, ___) => Container(
                            height: 150,
                            color: Colors.grey[300],
                            child: const Center(
                              child: Icon(Icons.image_not_supported, size: 48),
                            ),
                          ),
                        ),
                      );
                    }

                    // Non-image file (PDF, DOC, etc.) — show file tile
                    final displayName = local.split('/').last;
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey[300]!),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.insert_drive_file, size: 36, color: Colors.grey),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              displayName,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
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
          readOnly: isCompleted || !canAct,
        ),
        const SizedBox(height: 24),

        // Action Buttons
        if (canAct) ...[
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
        ] else if (isCompleted) ...[
          // If completed, indicate readonly/completed state and do not show action buttons
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Tutup'),
            ),
          ),
        ],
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
    final provider = context.watch<ActivityProvider>();

     return Column(
       crossAxisAlignment: CrossAxisAlignment.start,
       children: [
         const Text('Selesaikan Aktivitas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
         const SizedBox(height: 20),

         // Title field (allow minor edits during clock-out)
         CustomTextField(
           label: 'Judul Aktivitas',
           hint: 'Masukkan judul aktivitas',
           controller: _titleController,
         ),
         const SizedBox(height: 16),

         // Read-only RHK label
         Column(
           crossAxisAlignment: CrossAxisAlignment.start,
           children: [
             const Text(
               'Rencana Hasil Kerja',
               style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
             ),
             const SizedBox(height: 8),
             Container(
               width: double.infinity,
               padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
               decoration: BoxDecoration(
                 color: Colors.grey[50],
                 border: Border.all(color: Colors.grey[300]!),
                 borderRadius: BorderRadius.circular(8),
               ),
               child: provider.isWorkplansLoading
                   ? Row(
                       children: const [
                         SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                         SizedBox(width: 12),
                         Text('Memuat RHK...', style: TextStyle(color: Colors.grey)),
                       ],
                     )
                   : Text(
                       provider.getWorkPlanById(_descriptionController.text)?.workPlan ?? (_descriptionController.text.isEmpty ? '-' : _descriptionController.text),
                       style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                     ),
             ),
             const SizedBox(height: 16),
           ],
         ),

         // Description (allow editing during clock-out)
         CustomTextField(
           label: 'Deskripsi Aktivitas',
           hint: 'Jelaskan aktivitas',
           controller: _workPlanController,
           maxLines: 3,
         ),
         const SizedBox(height: 12),

         // Clock out specific notes
         CustomTextField(
           label: 'Catatan',
           hint: 'Tambahkan catatan hasil pekerjaan',
           controller: _clockOutNotesController,
           maxLines: 3,
         ),
         const SizedBox(height: 20),

         // Verification Status Section (kept from previous design)
         Container(
           padding: const EdgeInsets.all(16),
           decoration: BoxDecoration(
             color: _getStatusColor(_verificationStatus).withAlpha((0.1 * 255).round()),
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

         // Rejection/Revision Notes - Display rejection reason prominently
         if (_verificationStatus == VerificationStatus.rejected ||
             _verificationStatus == VerificationStatus.revision) ...[
           Container(
             width: double.infinity,
             padding: const EdgeInsets.all(16),
             decoration: BoxDecoration(
               color: _verificationStatus == VerificationStatus.rejected
                   ? Colors.red[50]
                   : Colors.orange[50],
               borderRadius: BorderRadius.circular(12),
               border: Border.all(
                 color: _verificationStatus == VerificationStatus.rejected
                     ? Colors.red[300]!
                     : Colors.orange[300]!,
                 width: 1.5,
               ),
             ),
             child: Column(
               crossAxisAlignment: CrossAxisAlignment.start,
               children: [
                 Row(
                   children: [
                     Icon(
                       _verificationStatus == VerificationStatus.rejected
                           ? Icons.error_outline
                           : Icons.warning_amber_rounded,
                       color: _verificationStatus == VerificationStatus.rejected
                           ? Colors.red[700]
                           : Colors.orange[700],
                       size: 20,
                     ),
                     const SizedBox(width: 8),
                     Text(
                       _verificationStatus == VerificationStatus.rejected
                           ? 'Alasan Penolakan'
                           : 'Catatan Revisi',
                       style: TextStyle(
                         fontSize: 14,
                         fontWeight: FontWeight.bold,
                         color: _verificationStatus == VerificationStatus.rejected
                             ? Colors.red[700]
                             : Colors.orange[700],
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
                   ),
                   child: Text(
                     _verificationNotesController.text.isEmpty
                         ? 'Tidak ada catatan dari verifikator'
                         : _verificationNotesController.text,
                     style: TextStyle(
                       fontSize: 14,
                       color: _verificationNotesController.text.isEmpty
                           ? Colors.grey[600]
                           : Colors.grey[800],
                       height: 1.5,
                       fontStyle: _verificationNotesController.text.isEmpty
                           ? FontStyle.italic
                           : FontStyle.normal,
                     ),
                   ),
                 ),
               ],
             ),
           ),
           const SizedBox(height: 20),
         ],

         if (_isLateCompletion) ...[
           const Text('Terlambat menyelesaikan aktivitas'),
           const SizedBox(height: 8),
           TextField(
             controller: _lateReasonController,
             maxLength: 500,
             maxLines: 3,
             decoration: const InputDecoration(
               labelText: 'Alasan keterlambatan (wajib)',
               border: OutlineInputBorder(),
             ),
           ),
           const SizedBox(height: 16),
         ],
         const Text('Bukti Dukung*', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
         const SizedBox(height: 12),
         Wrap(
           spacing: 8,
           runSpacing: 8,
           children: [
             // OutlinedButton.icon(
             //   onPressed: () => _pickImage(ImageSource.camera),
             //   icon: const Icon(Icons.camera_alt),
             //   label: const Text('Kamera'),
             // ),
             OutlinedButton.icon(
               onPressed: () => _pickImage(ImageSource.gallery),
               icon: const Icon(Icons.photo_library),
               label: const Text('Galeri'),
             ),
            OutlinedButton.icon(
              onPressed: _pickDocument,
              icon: const Icon(Icons.attach_file),
              label: const Text('Pilih File'),
            ),
           ],
         ),
         if (_evidenceFile != null) ...[
           const SizedBox(height: 12),
           Builder(builder: (context) {
             final path = _evidenceFile!.path.toLowerCase();
             final isImage = path.endsWith('.jpg') || path.endsWith('.jpeg') || path.endsWith('.png');
             if (isImage) {
               return Column(
                 children: [
                   ClipRRect(
                     borderRadius: BorderRadius.circular(8),
                     child: Image.file(_evidenceFile!, height: 150, width: double.infinity, fit: BoxFit.contain, cacheWidth: 400),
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
               );
             } else {
               // Non-image file (pdf, doc, xls, etc.) — show file tile
               return Column(
                 children: [
                   Container(
                     width: double.infinity,
                     padding: const EdgeInsets.all(12),
                     decoration: BoxDecoration(
                       color: Colors.grey[100],
                       borderRadius: BorderRadius.circular(8),
                       border: Border.all(color: Colors.grey[300]!),
                     ),
                     child: Row(
                       children: [
                         const Icon(Icons.insert_drive_file, size: 36, color: Colors.grey),
                         const SizedBox(width: 12),
                         Expanded(
                           child: Text(
                             _evidenceFile!.path.split('/').last,
                             style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                             overflow: TextOverflow.ellipsis,
                           ),
                         ),
                         IconButton(
                           icon: const Icon(Icons.close, size: 18),
                           onPressed: () => setState(() => _evidenceFile = null),
                           padding: EdgeInsets.zero,
                         ),
                       ],
                     ),
                   ),
                 ],
               );
             }
           }),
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
