import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../data/models/activity_model.dart';
import '../../../logic/activity_provider.dart';
import '../../shared/widgets/late_badge.dart';
import 'activity_form_screen.dart';

class ActivityListScreen extends StatefulWidget {
  const ActivityListScreen({super.key});

  @override
  State<ActivityListScreen> createState() => _ActivityListScreenState();
}

/// Activities ordered newest-first by creation date (the date shown on each
/// card). Returns a sorted copy; does not mutate the input list.
List<ActivityModel> sortActivitiesByNewest(List<ActivityModel> activities) {
  final sorted = [...activities];
  sorted.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return sorted;
}

class _ActivityListScreenState extends State<ActivityListScreen> {
  static const int _pageSize = 10;
  int _currentPage = 1;
  Map<String, dynamic>? _scheduleContext;
  bool _checkingSchedule = false;

  Future<Map<String, dynamic>?> _loadSchedule() async {
    try {
      final result = await context.read<ActivityProvider>().getActivityScheduleContext();
      if (mounted) setState(() => _scheduleContext = result);
      return result;
    } catch (_) {
      if (mounted) setState(() => _scheduleContext = null);
      return null;
    }
  }

  Widget _scheduleInfo() {
    final schedule = _scheduleContext?['schedule'];
    final message = _scheduleContext?['message'];
    if (schedule is! Map) {
      return Text(message is String
          ? message
          : 'Jadwal belum tersedia. Tarik untuk memuat ulang.');
    }
    DateTime wita(String value) => DateTime.parse(value).toUtc().add(const Duration(hours: 8));
    final start = wita(schedule['startTime'] as String);
    final end = wita(schedule['endTime'] as String);
    final time = DateFormat('HH.mm');
    final nextDay = start.day == end.day ? '' : ' (hari berikutnya)';
    final label = ShiftType.fromJson(schedule['shiftType']).label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Shift $label · ${time.format(start)}–${time.format(end)} WITA$nextDay'),
        if (message is String) Text(message),
      ],
    );
  }

  // Clock & location state
  String _currentTime = DateFormat('HH.mm').format(DateTime.now());
  Timer? _clockTimer;
  String? _location;
  bool _isLocationLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ActivityProvider>().loadAllActivities();
    });
    _loadSchedule();
    _initClock();
    _fetchLocation();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  void _initClock() {
    _updateTime();
    // Align to start of next minute then run periodic every minute
    final now = DateTime.now();
    final nextMinute = DateTime(now.year, now.month, now.day, now.hour, now.minute).add(const Duration(minutes: 1));
    final initialDelay = nextMinute.difference(now);
    Timer(initialDelay, () {
      _updateTime();
      _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) => _updateTime());
    });
  }

  void _updateTime() {
    if (!mounted) return;
    setState(() {
      _currentTime = DateFormat('HH.mm').format(DateTime.now());
    });
  }

  Future<void> _fetchLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        setState(() {
          _location = 'Location disabled';
          _isLocationLoading = false;
        });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever || permission == LocationPermission.denied) {
        if (!mounted) return;
        setState(() {
          _location = 'Permission denied';
          _isLocationLoading = false;
        });
        return;
      }

      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.best));
      final placemarks = await placemarkFromCoordinates(pos.latitude, pos.longitude);

      if (!mounted) return;

      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final parts = <String>[];
        if ((p.subLocality ?? '').isNotEmpty) parts.add(p.subLocality!);
        if ((p.locality ?? '').isNotEmpty) parts.add(p.locality!);
        if ((p.subAdministrativeArea ?? '').isNotEmpty) parts.add(p.subAdministrativeArea!);
        if ((p.administrativeArea ?? '').isNotEmpty) parts.add(p.administrativeArea!);

        final address = parts.join(', ');
        setState(() {
          _location = address.isNotEmpty ? address : '${p.locality ?? ''}';
          _isLocationLoading = false;
        });
      } else {
        setState(() {
          _location = 'Unknown location';
          _isLocationLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _location = 'Unable to get location';
        _isLocationLoading = false;
      });
    }
  }

  void _onLoadMore() {
    setState(() => _currentPage += 1);
  }

  @override
  Widget build(BuildContext context) {
    final activityProvider = context.watch<ActivityProvider>();
    final allActivities = sortActivitiesByNewest(activityProvider.activities);
    final pagedList = allActivities.take(_currentPage * _pageSize).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Daftar Aktivitas'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([context.read<ActivityProvider>().loadAllActivities(), _loadSchedule()]);
        },
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeaderCard(),
              const SizedBox(height: 12),
              _scheduleInfo(),
              const SizedBox(height: 12),
              _buildAddActivityButton(),
              const SizedBox(height: 20),
              _buildActivitySection(allActivities, pagedList),
            ],
          ),
        ),
      ),
    );
  }


  Widget _buildHeaderCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.orange,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.location_on, color: Colors.white, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: _isLocationLoading
                    ? Text('Mendeteksi lokasi...', style: AppTextStyles.bodySmall.copyWith(color: Colors.white))
                    : Text(_location ?? 'Unknown', style: AppTextStyles.bodySmall.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          Text(
            _currentTime,
            style: AppTextStyles.bodyRegular.copyWith(
              color: Colors.white,
              fontSize: 52,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddActivityButton() {
    final provider = context.read<ActivityProvider>();

    return GestureDetector(
      onTap: () async {
        final hasInProgress = provider.inProgressActivities.isNotEmpty;
        if (hasInProgress) {
          final confirm = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Aktivitas sedang berjalan'),
              content: const Text('Masih ada aktivitas yang sedang berjalan. Apakah Anda tetap ingin menambahkan aktivitas baru?'),
              actions: [
                TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Batal')),
                ElevatedButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Lanjut')),
              ],
            ),
          );
          if (confirm != true) return;
        }
        _navigateToActivityForm(null, readOnly: false);
      },
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.orange, width: 2),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.orange,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.add,
                color: Colors.white,
                size: 32,
              ),
            ),
            const SizedBox(height: 12, width: 500),
            Text(
              'Tambah Aktivitas Hari ini',
              style: AppTextStyles.bodyRegular.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActivitySection(
      List<ActivityModel> displayList,
      List<ActivityModel> pagedList,
      ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Total: ${displayList.length} aktivitas",
          style: AppTextStyles.bodySmall.copyWith(color: Colors.grey),
        ),
        const SizedBox(height: 12),
        if (displayList.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Text("Tidak ada aktivitas", style: AppTextStyles.bodySmall),
            ),
          )
        else ...[
          _buildActivityList(pagedList),
          if (displayList.length > pagedList.length) _buildLoadMoreButton(),
        ]
      ],
    );
  }

  Widget _buildActivityList(List<ActivityModel> activities) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: activities.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) => _buildActivityItem(activities[index]),
    );
  }

  Widget _buildLoadMoreButton() {
    return Align(
      alignment: Alignment.center,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: TextButton(
          onPressed: _onLoadMore,
          child: const Text('Load more'),
        ),
      ),
    );
  }

  Widget _buildActivityItem(ActivityModel activity) {
    final isCompleted = activity.status == ActivityStatus.done;
    final isInVerification = activity.status == ActivityStatus.inVerification;
    final isInProgress = activity.status == ActivityStatus.inProgress;
    final isCancelled = activity.status == ActivityStatus.cancelled;

    return RepaintBoundary(
      child: InkWell(
        // editable only when activity is in progress
        onTap: () => _navigateToActivityForm(activity.id, readOnly: !isInProgress),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isCompleted ? Colors.white : const Color(0xFFE3F2FD),
            borderRadius: BorderRadius.circular(12),
            border: isCompleted ? Border.all(color: Colors.grey.shade200) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: _buildActivityInfo(activity),
              ),
              _buildActionButton(activity, isInProgress, isInVerification, isCompleted, isCancelled),
            ],
          ),
        ),
      ),
    );
  }


  Widget _buildActivityInfo(ActivityModel activity) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          DateFormat('dd MMM yyyy').format(activity.workDate),
          style: AppTextStyles.bodySmall,
        ),
        const SizedBox(height: 4),
        Text(
          activity.title,
          style: AppTextStyles.bodyRegular.copyWith(fontWeight: FontWeight.w600),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        _buildShiftBadge(activity.shiftType),
        if (activity.isLate) ...[
          const SizedBox(height: 6),
          const LateBadge(),
        ],
        if (activity.status == ActivityStatus.rejected && (activity.rejectionReason != null && activity.rejectionReason!.isNotEmpty))
          Padding(
            padding: const EdgeInsets.only(top: 6.0),
            child: Text('Alasan penolakan: ${activity.rejectionReason}', style: AppTextStyles.bodySmall.copyWith(color: Colors.redAccent)),
          ),
        if (activity.status == ActivityStatus.cancelled && (activity.rejectionReason != null && activity.rejectionReason!.isNotEmpty))
          Padding(
            padding: const EdgeInsets.only(top: 6.0),
            child: Text('Alasan pembatalan: ${activity.rejectionReason}', style: AppTextStyles.bodySmall.copyWith(color: Colors.redAccent)),
          ),
      ],
    );
  }

  Widget _buildShiftBadge(ShiftType shift) {
    final color = switch (shift) {
      ShiftType.reguler => Colors.grey.shade800,
      ShiftType.pagi => Colors.brown.shade700,
      ShiftType.siang => Colors.deepOrange.shade900,
      ShiftType.malam => Colors.indigo.shade700,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          shift.label,
          style: AppTextStyles.bodySmall.copyWith(color: color),
        ),
      ),
    );
  }

  Widget _buildActionButton(ActivityModel activity, bool isInProgress, bool isInVerification, bool isCompleted, bool isCancelled) {
    String buttonText;
    Color buttonColor;
    bool isDisabled;

    if (isCompleted) {
      buttonText = 'Selesai';
      buttonColor = AppColors.green;
      isDisabled = true;
    } else if (isInVerification) {
      buttonText = 'Proses Verifikasi';
      buttonColor = Colors.blue;
      isDisabled = true;
    } else if (isCancelled) {
      buttonText = 'Ditolak';
      buttonColor = Colors.red;
      isDisabled = true;
    } else {
      buttonText = 'Selesaikan';
      buttonColor = AppColors.orange;
      isDisabled = false;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ElevatedButton(
          onPressed: isDisabled ? null : () => _navigateToActivityForm(activity.id, readOnly: false, finish: true),
          style: ElevatedButton.styleFrom(
            backgroundColor: buttonColor,
            disabledBackgroundColor: buttonColor,
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          ),
          child: Text(
            buttonText,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  Future<void> _navigateToActivityForm(String? activityId, {required bool readOnly, bool finish = false}) async {
    final provider = context.read<ActivityProvider>();
    if (_checkingSchedule) return;
    Map<String, dynamic>? timing;
    final activity = activityId == null ? null : provider.getActivityById(activityId);
    if (activityId == null || finish || activity?.status == ActivityStatus.inProgress) {
      _checkingSchedule = true;
      try {
        timing = activityId == null
            ? await _loadSchedule()
            : await provider.getActivityScheduleContext(
                provider.getActivityById(activityId)?.serverId ?? activityId,
              );
      } catch (_) {
        timing = null;
      } finally {
        _checkingSchedule = false;
      }
      if (!mounted) return;
      final canFinish = timing?['canFinish'] == true;
      final isLate = timing?['isLate'] == true;
      final canStart = timing?['canStart'] == true;
      final canProceed = activityId == null ? canStart : canFinish && (finish || !isLate);
      if (!canProceed) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(timing?['message'] as String? ??
              (isLate ? 'Aktivitas terlambat hanya bisa diselesaikan.' : 'Jadwal belum bisa dicek. Coba lagi.')),
        ));
        return;
      }
    }
    final schedule = timing?['schedule'];
    final isLate = timing?['isLate'] == true;
    final result = await Navigator.push<bool?>(
      context,
      MaterialPageRoute(
        builder: (context) => ActivityFormScreen(
          activityId: activityId,
          scheduledShift: schedule is Map ? ShiftType.fromJson(schedule['shiftType']) : null,
          isLateCompletion: isLate,
          isEditMode: !finish && (activityId != null), // edit when not finishing
          readOnly: readOnly,
        ),
      ),
    );

    // If the form returned 'true', refresh the list to reflect updates/deletes
    if (result == true) {
      await provider.loadAllActivities();
      await provider.loadActivityStats();
      if (mounted) setState(() {});
    }
  }
}
