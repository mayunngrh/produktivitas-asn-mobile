import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../data/models/validator_activity_model.dart';
import '../../../data/models/activity_model.dart';
import '../../../logic/activity_provider.dart';
import '../../shared/widgets/late_badge.dart';
import 'verification_form_screen.dart';

class AssigneeActivitiesScreen extends StatefulWidget {
  final String assigneeName;
  final String? jobTitle;
  final String productivity;
  final String asnId;
  final String? userId;

  const AssigneeActivitiesScreen({
    super.key,
    required this.assigneeName,
    this.jobTitle,
    required this.productivity,
    required this.asnId,
    this.userId,
  });

  @override
  State<AssigneeActivitiesScreen> createState() => _AssigneeActivitiesScreenState();
}

class _AssigneeActivitiesScreenState extends State<AssigneeActivitiesScreen> {
  List<ValidatorActivityModel> _activities = [];
  bool _isLoading = true;
  String? _errorMessage;
  String? _effectiveUserId;

  // Flat list of grouped items for efficient ListView.builder
  List<_GroupedItem> _groupedItems = [];

  @override
  void initState() {
    super.initState();
    _fetchActivities();
  }

  Future<void> _fetchActivities() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final activityProvider = context.read<ActivityProvider>();

      // Determine the effective user ID first
      String? effectiveId = (widget.userId != null && widget.userId!.isNotEmpty)
          ? widget.userId
          : (widget.asnId.isNotEmpty ? widget.asnId : null);

      if (effectiveId == null || effectiveId.isEmpty) {
        throw Exception('Tidak ada ID yang tersedia untuk mengambil aktivitas');
      }

      _effectiveUserId = effectiveId;

      // Load activities first — the response includes userId (activity owner's account ID)
      debugPrint('📥 Loading activities for user: $effectiveId');
      List<ValidatorActivityModel> activities = await activityProvider.getActivitiesForAssignee(
        userId: effectiveId,
        limit: 500,
      );
      activities = activities.where((activity) => activity.status != ActivityStatus.inProgress).toList();

      // Use activityUserId from the response for /asn/work-plan/user/{userId}
      final workplanUserId = activities.isNotEmpty
          ? (activities.first.activityUserId ?? effectiveId)
          : effectiveId;
      debugPrint('📥 Loading workplans for userId: $workplanUserId');
      await activityProvider.loadWorkPlans(userId: workplanUserId);

      // Build grouped items for efficient rendering
      _groupedItems = _buildGroupedItems(activities);

      setState(() {
        _activities = activities;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Gagal memuat aktivitas: $e';
        _isLoading = false;
      });
    }
  }

  List<_GroupedItem> _buildGroupedItems(List<ValidatorActivityModel> activities) {
    final Map<String, List<ValidatorActivityModel>> groupedByDate = {};
    for (var activity in activities) {
      final dateKey = DateFormat('d MMM yyyy').format(activity.workDate);
      if (!groupedByDate.containsKey(dateKey)) {
        groupedByDate[dateKey] = [];
      }
      groupedByDate[dateKey]!.add(activity);
    }

    final sortedDates = groupedByDate.keys.toList()
      ..sort((a, b) {
        final dateA = DateFormat('d MMM yyyy').parse(a);
        final dateB = DateFormat('d MMM yyyy').parse(b);
        return dateB.compareTo(dateA);
      });

    final items = <_GroupedItem>[];
    for (var i = 0; i < sortedDates.length; i++) {
      final dateKey = sortedDates[i];
      items.add(_GroupedItem.dateHeader(dateKey, i == 0));
      for (var activity in groupedByDate[dateKey]!) {
        items.add(_GroupedItem.activity(activity));
      }
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFFFFA000);

    return Scaffold(
      backgroundColor: const Color(0xFFFAF1E9),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFAF1E9),
        elevation: 0,
        title: const Text(
          "Verifikasi",
          style: TextStyle(
            color: Colors.black87,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.black87),
      ),
      body: Column(
        children: [
          // Header Card with Assignee Info
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black12,
                    offset: Offset(0, 2),
                    blurRadius: 6,
                  )
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            RichText(
                              text: TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${widget.assigneeName} - ',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                  TextSpan(
                                    text: widget.jobTitle ?? '-',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            // Text(
                            //   widget.productivity,
                            //   style: const TextStyle(
                            //     fontSize: 36,
                            //     fontWeight: FontWeight.w700,
                            //     color: Colors.white,
                            //     height: 1.0,
                            //   ),
                            // ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.person_outline,
                          color: accent,
                          size: 24,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),

          // Activities List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _errorMessage!,
                              style: const TextStyle(fontSize: 14, color: Colors.red),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: _fetchActivities,
                              child: const Text('Coba Lagi'),
                            ),
                          ],
                        ),
                      )
                    : _activities.isEmpty
                        ? const Center(
                            child: Text(
                              'Tidak ada aktivitas',
                              style: TextStyle(fontSize: 14, color: Colors.black54),
                            ),
                          )
                        : Container(
                            margin: const EdgeInsets.symmetric(horizontal: 16),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: accent, width: 1.5),
                            ),
                            child: ListView.builder(
                              itemCount: _groupedItems.length,
                              itemBuilder: (context, index) {
                                final item = _groupedItems[index];
                                if (item.isDateHeader) {
                                  return Padding(
                                    padding: EdgeInsets.only(
                                      top: item.isFirstHeader ? 0 : 20,
                                      bottom: 12,
                                    ),
                                    child: Text(
                                      item.date!,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.black87,
                                      ),
                                    ),
                                  );
                                }
                                return _ActivityItem(
                                  activity: item.activity!,
                                  onTap: () async {
                                    final result = await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => VerificationFormScreen(
                                          activityId: item.activity!.id,
                                          userId:  _effectiveUserId,
                                        ),
                                      ),
                                    );
                                    if (result == true && mounted) {
                                      Navigator.of(context).pop(true);
                                    }
                                  },
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class _ActivityItem extends StatelessWidget {
  final ValidatorActivityModel activity;
  final VoidCallback onTap;

  const _ActivityItem({
    required this.activity,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat('dd MMM yyyy').format(activity.workDate),
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    activity.title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: Colors.black87,
                    ),
                  ),
                  // Show RHk from workPlanId
                  Consumer<ActivityProvider>(
                    builder: (context, activityProvider, child) {
                      String rhk = activity.rhk;
                      
                      // If rhk is empty, try to resolve from workPlanId
                      if (rhk.isEmpty && activity.workPlanId != null && activity.workPlanId!.isNotEmpty) {
                        final workPlan = activityProvider.getWorkPlanById(activity.workPlanId!);
                        if (workPlan != null) {
                          rhk = workPlan.workPlan;
                        }
                      }
                      
                      if (rhk.isNotEmpty) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 2.0),
                          child: Text(
                            rhk,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.black54,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        );
                      }
                      
                      return const SizedBox.shrink();
                    },
                  ),
                  if ((activity.status == ActivityStatus.rejected || activity.status == ActivityStatus.cancelled) &&
                      (activity.rejectionReason != null && activity.rejectionReason!.isNotEmpty))
                    Padding(
                      padding: const EdgeInsets.only(top: 4.0),
                      child: Text(
                        activity.status == ActivityStatus.rejected
                          ? 'Alasan penolakan: ${activity.rejectionReason}'
                          : 'Alasan pembatalan: ${activity.rejectionReason}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFFF44336),
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (activity.lateReason?.trim().isNotEmpty == true) ...[
              const LateBadge(),
              const SizedBox(width: 8),
            ],
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _StatusIcon(status: activity.status),
                if (activity.status == ActivityStatus.inVerification) ...[
                  const SizedBox(height: 6),
                  _DeadlineChip(activity: activity),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DeadlineChip extends StatelessWidget {
  final ActivityModel activity;
  const _DeadlineChip({required this.activity});

  @override
  Widget build(BuildContext context) {
    if (activity.isVerificationExpired) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFFFEBEE),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFFCC1717)),
        ),
        child: const Text(
          'Kedaluwarsa',
          style: TextStyle(fontSize: 9, color: Color(0xFFCC1717), fontWeight: FontWeight.w700),
        ),
      );
    }
    final days = activity.verificationDaysRemaining;
    if (days == null) return const SizedBox.shrink();
    final isUrgent = days <= 2;
    final fg = isUrgent ? const Color(0xFFCC1717) : const Color(0xFF8A5A00);
    final bg = isUrgent ? const Color(0xFFFFEBEE) : const Color(0xFFFFF4E5);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: fg.withOpacity(0.4)),
      ),
      child: Text(
        'Sisa $days hari',
        style: TextStyle(fontSize: 9, color: fg, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  final ActivityStatus status;

  const _StatusIcon({required this.status});

  @override
  Widget build(BuildContext context) {
    IconData icon;
    Color color;

    switch (status) {
      case ActivityStatus.done:
        icon = Icons.check_circle;
        color = const Color(0xFF4CAF50);
        break;
      case ActivityStatus.cancelled:
        icon = Icons.cancel;
        color = const Color(0xFFF44336);
        break;
      case ActivityStatus.rejected:
        icon = Icons.cancel;
        color = const Color(0xFFF44336);
        break;
      case ActivityStatus.inVerification:
      case ActivityStatus.inProgress:
        icon = Icons.warning;
        color = const Color(0xFFFFA000);
        break;
    }

    return Icon(
      icon,
      size: 28,
      color: color,
    );
  }
}

/// Flat representation of grouped items for efficient ListView.builder rendering
class _GroupedItem {
  final bool isDateHeader;
  final String? date;
  final bool isFirstHeader;
  final ValidatorActivityModel? activity;

  _GroupedItem.dateHeader(this.date, this.isFirstHeader)
      : isDateHeader = true,
        activity = null;

  _GroupedItem.activity(this.activity)
      : isDateHeader = false,
        date = null,
        isFirstHeader = false;
}
