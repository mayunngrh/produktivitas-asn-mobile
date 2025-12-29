import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../../logic/activity_provider.dart';
import '../../../data/models/activity_model.dart';
import '../../../core/theme/app_colors.dart';
import 'activity_form_screen.dart';

class ActivityListScreen extends StatefulWidget {
  final String? workPlanId;
  final String? workPlanTitle;

  const ActivityListScreen({
    super.key,
    this.workPlanId,
    this.workPlanTitle,
  });

  @override
  State<ActivityListScreen> createState() => _ActivityListScreenState();
}

class _ActivityListScreenState extends State<ActivityListScreen> {
  @override
  void initState() {
    super.initState();
    _loadActivities();
    // Fetch location for header
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ActivityProvider>().fetchUserLocation();
    });
  }

  Future<void> _loadActivities() async {
    final provider = context.read<ActivityProvider>();
    await provider.loadActivities(workPlanId: widget.workPlanId);
  }

  Future<void> _refreshActivities() async {
    await _loadActivities();
  }

  void _openClockInForm() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const ActivityFormScreen(activityId: null),
      ),
    );
    if (result == true) {
      _refreshActivities();
    }
  }

  void _openClockOutForm(ActivityModel activity) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ActivityFormScreen(activityId: activity.id),
      ),
    );
    if (result == true) {
      _refreshActivities();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ActivityProvider>();
    final activities = widget.workPlanId != null
        ? provider.getActivitiesByWorkPlan(widget.workPlanId!)
        : provider.activities;
    final now = DateTime.now();
    final timeString = DateFormat('HH.mm').format(now);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Aktivitas'),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: Colors.black87,
      ),
      body: Column(
        children: [
          // Header: Location + Big Time
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primaryBlue,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.location_on, color: Colors.white, size: 14),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          provider.currentAddress,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    timeString,
                    style: const TextStyle(color: Colors.white, fontSize: 42, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),

          // + Tambah Aktivitas Card
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: InkWell(
              onTap: _openClockInForm,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 32),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primaryBlue.withOpacity(0.3), width: 1.5),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: const Color(0xFFE3F2FD),
                      child: Icon(Icons.add, color: AppColors.primaryBlue, size: 32),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Tambah Aktivitas Hari ini',
                      style: TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // List
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshActivities,
              child: provider.isLoading && activities.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : activities.isEmpty
                      ? _buildEmptyState()
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          itemCount: activities.length,
                          itemBuilder: (context, index) {
                            final activity = activities[index];
                            return _buildActivityRow(activity);
                          },
                        ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityRow(ActivityModel activity) {
    final isDone = activity.status == ActivityStatus.done;
    final isInProgress = activity.status == ActivityStatus.inProgress;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDone ? Colors.white : const Color(0xFFE3F2FD),
        borderRadius: BorderRadius.circular(12),
        border: isDone ? Border.all(color: Colors.grey.shade300, width: 1) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat('dd MMM yyyy').format(activity.startTime),
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 6),
                Text(
                  activity.description.isNotEmpty ? activity.description : activity.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ElevatedButton(
            onPressed: isDone ? null : () => _openClockOutForm(activity),
            style: ElevatedButton.styleFrom(
              backgroundColor: isDone ? AppColors.green : AppColors.orange,
              disabledBackgroundColor: AppColors.green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              elevation: 0,
            ),
            child: Text(
              isDone ? 'Selesai' : 'Selesaikan',
              style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.bold),

            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_outlined, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            'Belum ada aktivitas',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: Colors.grey[600]),
          ),
          const SizedBox(height: 8),
          Text(
            'Tap tombol + untuk memulai',
            style: TextStyle(fontSize: 14, color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }
}

