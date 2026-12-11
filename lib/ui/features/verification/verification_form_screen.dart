import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../logic/activity_provider.dart';
import '../../../data/models/activity_model.dart';
import '../../../data/models/validator_activity_model.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/evidence_access.dart';

class VerificationFormScreen extends StatefulWidget {
  final String activityId;
  final String? userId;

  const VerificationFormScreen({
    super.key,
    required this.activityId,
    this.userId,
  });

  @override
  State<VerificationFormScreen> createState() => _VerificationFormScreenState();
}

class _VerificationFormScreenState extends State<VerificationFormScreen> {
  late Future<ActivityModel?> _activityFuture;
  bool _isProcessing = false;
  // Captured at the moment a successful approve call returns. Overrides
  // activity.verifiedAt for display, so the verifier sees the timestamp
  // immediately without re-fetching from the server.
  DateTime? _justVerifiedAt;

  @override
  void initState() {
    super.initState();
    _activityFuture = _fetchActivityDetail();
  }

  Future<ActivityModel?> _fetchActivityDetail() async {
    try {
      final activityProvider = context.read<ActivityProvider>();

      // Check in-memory cache from AssigneeActivitiesScreen first.
      // getActivitiesForAssignee() fetched from /validator/activities/user/{id}
      // which embeds the full workPlan object — rhk is already resolved there.
      if (widget.userId != null && widget.userId!.isNotEmpty) {
        final cached = activityProvider.getAssigneeActivities(widget.userId!);
        try {
          final match = cached.firstWhere((a) => a.id == widget.activityId);
          debugPrint('✅ Found activity in cache with rhk="${match.rhk}"');
          if (match.evidenceUrl?.trim().isNotEmpty == true) {
            _triggerWorkplanLoad(match);
            return match;
          }
        } catch (_) {
          // not in cache — fall through to network fetch
        }
      }

      // Try direct GET /activity/:id first (most efficient)
      try {
        debugPrint('🔎 Fetching activity by id: ${widget.activityId}');
        final activity = await activityProvider.getActivity(widget.activityId);
        if (activity != null) {
          debugPrint('✅ Fetched activity via GET /activity/:id: id=${activity.id} evidenceUrl=${activity.evidenceUrl} status=${activity.status}');
          _triggerWorkplanLoad(activity);
          return activity;
        }
      } catch (e) {
        debugPrint('⚠️ GET /activity/:id failed: $e, trying validator endpoint...');
      }

      // Fallback: Try validator endpoint for activities owned by other users
      try {
        debugPrint('🔎 Fetching activity as validator from /validator/activities');
        final validatorActivities = await activityProvider.getValidatorActivities(limit: 100, offset: 0);

        // Search for the specific activity by id
        ActivityModel? found;
        for (var a in validatorActivities) {
          if (a.id == widget.activityId) {
            found = a;
            break;
          }
        }

        if (found != null) {
          debugPrint('✅ Found activity via validator endpoint: id=${found.id} evidenceUrl=${found.evidenceUrl} status=${found.status}');
          _triggerWorkplanLoad(found);
          return found;
        }

        debugPrint('⚠️ Activity not found in validator activities list');
      } catch (e) {
        debugPrint('⚠️ Validator activities fetch failed: $e');
      }

      throw Exception('Activity not found');
    } catch (e) {
      debugPrint('❌ Error fetching activity detail: $e');
      rethrow;
    }
  }

  void _triggerWorkplanLoad(ActivityModel activity) {
    // Prefer activityUserId from the validator response (top-level userId field)
    // which is the correct key for /asn/work-plan/user/{userId}.
    String uid = '';
    if (activity is ValidatorActivityModel && (activity.activityUserId?.isNotEmpty ?? false)) {
      uid = activity.activityUserId!;
    } else {
      uid = widget.userId ?? '';
    }
    if (uid.isEmpty) return;
    // Defer past the current build frame — loadWorkPlans calls notifyListeners()
    // immediately, which throws if called synchronously during initState/build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ActivityProvider>().loadWorkPlans(userId: uid);
      }
    });
  }

  Future<void> _handleApprove(ActivityModel activity) async {
    setState(() => _isProcessing = true);

    try {
      final activityProvider = context.read<ActivityProvider>();
      final success = await activityProvider.approveActivityAsValidator(activity.id);

      if (success && mounted) {
        // Capture the verification timestamp at the instant the call succeeded.
        // Stay on the form so the verifier sees the new "Diverifikasi pada"
        // field; they tap "Selesai" to dismiss.
        setState(() => _justVerifiedAt = DateTime.now());
        NotificationService.showSuccess('Aktivitas berhasil disetujui');
      }
    } catch (e) {
      if (mounted) {
        NotificationService.showError('Gagal menyetujui aktivitas: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  Future<void> _handleReject(ActivityModel activity) async {
    // Show dialog to get rejection reason
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => _RejectReasonDialog(),
    );

    // Guard against empty reason to avoid backend error
    if (reason == null || reason.trim().isEmpty) {
      return;
    }

    setState(() => _isProcessing = true);

    try {
      final activityProvider = context.read<ActivityProvider>();
      final success = await activityProvider.rejectActivityAsValidator(activity.id, reason: reason.trim());

      if (success && mounted) {
        NotificationService.showInfo('Aktivitas berhasil ditolak');
        Navigator.of(context).pop(true); // Return true to indicate refresh needed
      }
    } catch (e) {
      if (mounted) {
        NotificationService.showError('Gagal menolak aktivitas: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  Future<void> _downloadFile(String? url, String? fileName) async {
    if (url == null) {
      NotificationService.showError('File URL tidak ditemukan');
      return;
    }

    try {
      NotificationService.showInfo('Mengunduh file...');

      // Get downloads directory
      final directory = await getDownloadsDirectory();
      if (directory == null) {
        NotificationService.showError('Tidak dapat akses folder Download');
        return;
      }

      // Extract filename from URL if not provided
      final displayName = fileName ?? url.split('/').last;
      final filePath = '${directory.path}/$displayName';

      final bytes = await loadPrivateEvidence(url);
      await File(filePath).writeAsBytes(bytes);

      if (!mounted) return;
      NotificationService.showSuccess('File berhasil diunduh ke Downloads');
    } catch (e) {
      if (!mounted) return;
      NotificationService.showError('Gagal mengunduh file: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFFFEF6EE);
    const fieldText = TextStyle(color: Colors.black87, fontSize: 13);
    const labelText = TextStyle(color: Colors.black87, fontSize: 13, fontWeight: FontWeight.w600);

    return PopScope(
      // Block the default pop after a successful approval so we can re-pop
      // with `true` — guarantees the list screen refreshes regardless of
      // whether the verifier exits via "Selesai", the AppBar arrow, or
      // the system back gesture.
      canPop: _justVerifiedAt == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && mounted) {
          Navigator.of(context).pop(true);
        }
      },
      child: Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        centerTitle: false,
        title: const Text(
          'Verifikasi',
          style: TextStyle(color: Colors.black87, fontSize: 20, fontWeight: FontWeight.w700),
        ),
        iconTheme: const IconThemeData(color: Colors.black87),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          // Propagate the in-session approval so the list refreshes.
          onPressed: () => Navigator.of(context).pop(_justVerifiedAt != null),
        ),
      ),
      body: FutureBuilder<ActivityModel?>(
        future: _activityFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.red),
                  const SizedBox(height: 16),
                  Text('Error: ${snapshot.error}'),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Kembali'),
                  ),
                ],
              ),
            );
          }

          if (!snapshot.hasData || snapshot.data == null) {
            return const Center(child: Text('Data tidak ditemukan'));
          }

          final activity = snapshot.data!;

          // Debug: log what we receive to identify missing fields
          debugPrint('📋 DEBUG VerificationFormScreen:');
          debugPrint('   Activity ID: ${activity.id}');
          debugPrint('   Title: ${activity.title}');
          debugPrint('   RHK: "${activity.rhk}"');
          debugPrint('   workPlanId: ${activity.workPlanId}');
          debugPrint('   Description: ${activity.description}');
          debugPrint('   startTime: ${activity.startTime}');
          debugPrint('   endTime: ${activity.endTime}');
          debugPrint('   rawDuration: ${activity.duration}');
          debugPrint('   status: ${activity.status}');
          debugPrint('   computed duration: ${activity.getDuration.inSeconds}s');

          // Wrap in Consumer to access workplans and resolve RHK
          return Consumer<ActivityProvider>(
            builder: (context, activityProvider, child) {
              // Resolve RHK from workPlanId
              String resolvedRhk = activity.rhk;
              if (activity.workPlanId != null && activity.workPlanId!.isNotEmpty) {
                final workPlan = activityProvider.getWorkPlanById(activity.workPlanId!);
                if (workPlan != null) {
                  resolvedRhk = workPlan.workPlan;
                  debugPrint('✅ Resolved RHK from workPlanId ${activity.workPlanId}: "$resolvedRhk"');
                } else if (activity.rhk.isEmpty) {
                  debugPrint('⚠️ WorkPlan not found for id: ${activity.workPlanId}');
                }
              }

              final isExpired = activity.isVerificationExpired;
              final daysRemaining = activity.verificationDaysRemaining;

              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isExpired) ...[
                      _ExpiredBanner(),
                      const SizedBox(height: 12),
                    ] else if (daysRemaining != null) ...[
                      _DeadlineBanner(daysRemaining: daysRemaining),
                      const SizedBox(height: 12),
                    ],
                    const Text('Aktivitas', style: labelText),
                    const SizedBox(height: 4),
                    _ReadonlyField(initialValue: activity.title, style: fieldText),
                    const SizedBox(height: 12),
                    const Text('Rencana Hasil Kerja', style: labelText),
                    const SizedBox(height: 4),
                    _ReadonlyField(
                      initialValue: resolvedRhk.isEmpty ? '(tidak tersedia)' : resolvedRhk,
                      style: fieldText,
                      maxLines: 3,
                    ),
                const SizedBox(height: 12),
                const Text('Keterangan', style: labelText),
                const SizedBox(height: 4),
                _ReadonlyField(
                  initialValue: activity.description,
                  style: fieldText,
                  maxLines: 4,
                ),
                if (activity.notes != null && activity.notes!.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('Catatan', style: labelText),
                  const SizedBox(height: 4),
                  _ReadonlyField(
                    initialValue: activity.notes!,
                    style: fieldText,
                    maxLines: 4,
                  ),
                ],
                const SizedBox(height: 12),
                const Text('Waktu Aktivitas', style: labelText),
                const SizedBox(height: 4),
                _ReadonlyField(
                  initialValue: _formatDateTime(activity),
                  style: fieldText,
                ),
                const SizedBox(height: 12),
                Text(activity.lateReason == null ? 'Durasi' : 'Selang waktu sampai diselesaikan', style: labelText),
                const SizedBox(height: 4),
                _ReadonlyField(
                  initialValue: _formatDurationFromModel(activity),
                  style: fieldText,
                ),
                if (activity.lateReason != null) ...[
                  const SizedBox(height: 12),
                  const Text('Terlambat · Alasan keterlambatan', style: labelText),
                  const SizedBox(height: 4),
                  _ReadonlyField(initialValue: activity.lateReason!, style: fieldText, highlight: true, maxLines: 4),
                ],
                ActivityLocationRow(location: activity.location),
                // Verifier-approval timestamp. Prefer the just-captured local
                // value (set on successful approve in this session) so the
                // verifier sees feedback without a refresh; fall back to the
                // server-returned value when revisiting an approved activity.
                // Always visible — shows a placeholder before action so the
                // verifier knows the row exists and will populate on approve.
                const SizedBox(height: 12),
                const Text('Diverifikasi pada', style: labelText),
                const SizedBox(height: 4),
                _ReadonlyField(
                  initialValue: () {
                    final ts = _justVerifiedAt ?? activity.verifiedAt;
                    return ts == null
                        ? 'Belum diverifikasi'
                        : DateFormat('dd MMM yyyy, HH:mm').format(ts);
                  }(),
                  style: fieldText,
                ),
                // Show evidence if either URL or local path exists
                if (activity.evidenceUrl != null || activity.evidencePath != null) ...[
                  const SizedBox(height: 16),
                  const Text('Bukti Dukung', style: labelText),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () {
                      final src = activity.evidenceUrl ?? activity.evidencePath;
                      if (src == null) return;
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => EvidenceViewer(
                            source: src,
                            onDownload: (url, fileName) => _downloadFile(url, fileName),
                          ),
                        ),
                      );
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      child: Row(
                        children: [
                          const Icon(Icons.insert_drive_file_rounded, color: Color(0xFFFF9800)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              (activity.evidenceUrl ?? activity.evidencePath!)
                                  .split('/')
                                  .last,
                              style: const TextStyle(color: Colors.black87, fontSize: 14),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                if (_isProcessing)
                  const Center(child: CircularProgressIndicator())
                else
                  Builder(
                    builder: (context) {
                      // After a successful in-session approval we show a
                      // confirmation close button instead of approve/reject —
                      // status server-side may still read inVerification until
                      // the next refresh, so this local flag is what we trust.
                      if (_justVerifiedAt != null) {
                        return SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () => Navigator.of(context).pop(true),
                            child: const Text('Selesai'),
                          ),
                        );
                      }

                      final canAct = activity.status == ActivityStatus.inVerification && !isExpired;
                      if (!canAct) {
                        // If activity is not in verification, show a simple close button
                        return SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            child: const Text('Tutup'),
                          ),
                        );
                      }

                      // Otherwise show approve/reject buttons
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () => _handleApprove(activity),
                            icon: const Icon(Icons.check_circle, size: 18),
                            label: const Text('Terima'),
                            style: ElevatedButton.styleFrom(
                              foregroundColor: const Color(0xFF1B7C1A),
                              backgroundColor: const Color(0xFFC9F4C7),
                              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              elevation: 0,
                            ),
                          ),
                          const SizedBox(width: 12),
                          OutlinedButton.icon(
                            onPressed: () => _handleReject(activity),
                            icon: const Icon(Icons.cancel, size: 18, color: Color(0xFFCC1717)),
                            label: const Text('Tolak', style: TextStyle(color: Color(0xFFCC1717))),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFFCC1717)),
                              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                const SizedBox(height: 24),
              ],
            ),
          );
            },
          );
        },
      ),
    ),
    );
  }

  String _formatDateTime(ActivityModel activity) {
    final start = activity.startTime;
    final startTime = DateFormat('dd MMM yyyy, HH:mm').format(start);
    final end = activity.endTime;
    if (end != null) {
      final sameDay = start.year == end.year && start.month == end.month && start.day == end.day;
      final endTime = DateFormat(sameDay ? 'HH:mm' : 'dd MMM yyyy, HH:mm').format(end);
      return '$startTime - $endTime';
    }
    return startTime;
  }

  String _formatDuration(int? seconds) {
    if (seconds == null || seconds == 0) return '-';
    final hours = seconds ~/ 3600;
    final mins = (seconds % 3600) ~/ 60;
    if (hours > 0 && mins > 0) {
      return '$hours jam $mins menit';
    } else if (hours > 0) {
      return '$hours jam';
    } else {
      return '$mins menit';
    }
  }

  /// Format duration using the computed Duration from startTime/endTime.
  /// Falls back to raw `duration` field if endTime is missing.
  String _formatDurationFromModel(ActivityModel activity) {
    // Primary: use computed Duration from startTime and endTime
    final d = activity.getDuration;
    if (d.inSeconds > 0) {
      return _formatDuration(d.inSeconds);
    }
    // Fallback: use raw duration field from server
    return _formatDuration(activity.duration == null ? null : activity.duration! * 60);
  }
}

class _ReadonlyField extends StatelessWidget {
  final String initialValue;
  final TextStyle style;
  final int maxLines;
  final bool highlight;

  const _ReadonlyField({
    required this.initialValue,
    required this.style,
    this.maxLines = 1,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      readOnly: true,
      initialValue: initialValue,
      maxLines: maxLines,
      style: style,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: highlight ? const Color(0xFFFFEBEE) : Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: highlight ? const Color(0xFFCC1717) : Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: highlight ? const Color(0xFFCC1717) : Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: highlight ? const Color(0xFFCC1717) : Colors.grey.shade500),
        ),
      ),
    );
  }
}

class _RejectReasonDialog extends StatefulWidget {
  @override
  State<_RejectReasonDialog> createState() => _RejectReasonDialogState();
}

class _RejectReasonDialogState extends State<_RejectReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Alasan Penolakan'),
      content: TextField(
        controller: _controller,
        decoration: const InputDecoration(
          hintText: 'Masukkan alasan penolakan',
          border: OutlineInputBorder(),
        ),
        maxLines: 3,
        autofocus: true,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () {
            if (_controller.text.trim().isEmpty) {
              NotificationService.showError('Alasan tidak boleh kosong');
              return;
            }
            Navigator.of(context).pop(_controller.text.trim());
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFCC1717),
            foregroundColor: Colors.white,
          ),
          child: const Text('Tolak'),
        ),
      ],
    );
  }
}

// Simple full-screen evidence viewer
class EvidenceViewer extends StatelessWidget {
  final String source;
  final Function(String, String)? onDownload;

  const EvidenceViewer({
    super.key,
    required this.source,
    this.onDownload,
  });

  bool get _isNetwork => source.startsWith('/activity/') || source.startsWith('http://') || source.startsWith('https://');

  static bool _isPdf(String s) {
    final lower = s.toLowerCase();
    return lower.endsWith('.pdf');
  }

  static bool _isImage(String s) {
    final lower = s.toLowerCase();
    return lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.gif') || lower.endsWith('.webp') || lower.endsWith('.bmp');
  }

  Future<void> _download(String fileName) async {
    try {
      final directory = await getDownloadsDirectory();
      if (directory == null) throw Exception('Folder Download tidak tersedia');
      final bytes = await loadPrivateEvidence(source);
      await File('${directory.path}/$fileName').writeAsBytes(bytes);
      NotificationService.showSuccess('File berhasil diunduh ke Downloads');
    } catch (_) {
      NotificationService.showError('Gagal mengunduh bukti. Muat ulang aktivitas dan coba lagi.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final fileName = source.split('/').last;
    final lower = fileName.toLowerCase();
    final isPdf = _isPdf(lower);
    final isImage = _isImage(lower);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Bukti', style: TextStyle(color: Colors.white)),
        actions: [
          // Show download button only for non-image files
          if (!isImage && _isNetwork)
            IconButton(
              icon: const Icon(Icons.download, color: Colors.white),
              tooltip: 'Unduh File',
              onPressed: () => onDownload != null ? onDownload!(source, fileName) : _download(fileName),
            ),
        ],
      ),
      body: Center(
        child: Builder(
            builder: (context) {
              if (isPdf) {
                // Use the PDF viewer for PDFs
                if (_isNetwork) {
                  return FutureBuilder<Uint8List>(
                    future: loadPrivateEvidence(source),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) return const _EvidenceError();
                      if (!snapshot.hasData) return const CircularProgressIndicator();
                      return SfPdfViewer.memory(snapshot.data!);
                    },
                  );
                } else {
                  return SfPdfViewer.file(File(source));
                }
              }

              if (isImage) {
                // Allow interactive zoom for images
                return InteractiveViewer(
                  panEnabled: true,
                  minScale: 0.5,
                  maxScale: 4,
                  child: _isNetwork
                      ? FutureBuilder<Uint8List>(
                    future: loadPrivateEvidence(source),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) return const _EvidenceError();
                      if (!snapshot.hasData) return const CircularProgressIndicator();
                      return Image.memory(snapshot.data!, fit: BoxFit.contain, cacheWidth: 1600,
                        errorBuilder: (context, error, stack) => const _EvidenceError());
                    },
                  )
                      : Image.file(
                    File(source),
                    fit: BoxFit.contain,
                    cacheWidth: 1600,
                    errorBuilder: (context, error, stack) => const _EvidenceError(),
                  ),
                );
              }

              // Fallback for other file types: show a file tile with filename
              return Container(
                padding: const EdgeInsets.all(20),
                color: Colors.black,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.insert_drive_file, color: Colors.white70, size: 64),
                    const SizedBox(height: 12),
                    Text(
                      fileName,
                      style: const TextStyle(color: Colors.white70),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              );
            }
        ),
      ),
    );
  }
}

class _ExpiredBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEE),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFCC1717)),
      ),
      child: Row(
        children: const [
          Icon(Icons.access_time_filled, color: Color(0xFFCC1717), size: 20),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Kedaluwarsa — batas 7 hari kerja terlewati. Aktivitas tidak dapat diverifikasi lagi.',
              style: TextStyle(color: Color(0xFFCC1717), fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeadlineBanner extends StatelessWidget {
  final int daysRemaining;
  const _DeadlineBanner({required this.daysRemaining});

  @override
  Widget build(BuildContext context) {
    final isUrgent = daysRemaining <= 2;
    final bg = isUrgent ? const Color(0xFFFFEBEE) : const Color(0xFFFFF4E5);
    final fg = isUrgent ? const Color(0xFFCC1717) : const Color(0xFF8A5A00);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fg.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, color: fg, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Sisa $daysRemaining hari untuk diverifikasi',
              style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _EvidenceError extends StatelessWidget {
  const _EvidenceError();
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: const [
        Icon(Icons.broken_image, color: Colors.white70, size: 48),
        SizedBox(height: 12),
        Text('Tidak dapat menampilkan bukti', style: TextStyle(color: Colors.white70)),
      ],
    );
  }
}

/// Renders the activity's clock-in coordinates with a tap-to-open Maps button.
/// Silently hides itself when the stored value is missing or unparseable so
/// older records (clocked in before the feature shipped) don't show an empty row.
class ActivityLocationRow extends StatelessWidget {
  final String? location;
  const ActivityLocationRow({super.key, required this.location});

  @override
  Widget build(BuildContext context) {
    final coords = _parseCoords(location);
    if (coords == null) {
      final value = location?.trim();
      if (value == null || value.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Lokasi Mulai Aktivitas', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            Text(value),
          ],
        ),
      );
    }
    final (lat, lng) = coords;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Lokasi Mulai Aktivitas',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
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
                    style: const TextStyle(fontSize: 14),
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
