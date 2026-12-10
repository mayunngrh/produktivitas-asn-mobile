import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../data/models/activity_model.dart';
import '../../../../logic/auth_provider.dart';
import '../../../../logic/activity_provider.dart';
import '../../../../logic/asn_provider.dart';
import '../../../data/models/verification_status_model.dart';
import '../../../logic/validator_provider.dart';
import '../activity/activity_form_screen.dart';
import '../verification/verification_list_screen.dart';
import '../verification/assignee_activities_screen.dart';
import 'widgets/verifikator_card.dart';
import 'widgets/productivity_card.dart';
import 'widgets/stat_card.dart';
import 'widgets/presensi_card.dart';
import '../../shared/widgets/late_badge.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => DashboardScreenState();
}

class DashboardScreenState extends State<DashboardScreen> {
  static const String _filterWeekly = "Mingguan";
  static const String _filterMonthly = "Bulanan";
  static const String _filterYearly = "Tahunan";
  static const int _pageSize = 5;

  String _selectedFilter = "Bulanan";
  int _currentPage = 1;
  int _currentVerifikatorPage = 1;

  // Current user ranking data
  int? _currentUserProductivityRank;
  int? _currentUserProductivityTotal;
  int? _currentUserActivityRank;
  int? _currentUserActivityTotal;
  bool _isLoadingRankings = false;
  double? _monthlyProductivity;
  int _dashboardRefresh = 0;
  Timer? _lateStatusTimer;

  @override
  void initState() {
    super.initState();
    _lateStatusTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      refreshDashboard();
    });
  }

  @override
  void dispose() {
    _lateStatusTimer?.cancel();
    super.dispose();
  }

  /// Re-pulls the dashboard data, including the ASN's configured TPP.
  /// Invoked from initState, pull-to-refresh, and MainLayout tab focus.
  Future<void> refreshDashboard() async {
    if (!mounted) return;
    final refresh = ++_dashboardRefresh;
    final activityProvider = context.read<ActivityProvider>();
    final asnProvider = context.read<AsnProvider>();
    final validatorProvider = context.read<ValidatorProvider>();

    activityProvider.clearDashboardRankingCache();

    final productivity = activityProvider.loadActivityStats();
    await Future.wait([
      activityProvider.loadActivities(),
      productivity,
      validatorProvider.fetchValidatorAssignees(),
      asnProvider.loadCurrentUserAsn(),
    ]);

    final score = await productivity;
    if (!mounted || refresh != _dashboardRefresh) return;
    setState(() => _monthlyProductivity = score);
    await _loadCurrentUserRankings();
  }
  
  Future<void> _loadCurrentUserRankings() async {
    final activityProvider = context.read<ActivityProvider>();

    setState(() {
      _isLoadingRankings = true;
    });

    try {
      // Map filter to period parameter
      String period;
      if (_selectedFilter == _filterWeekly) {
        period = 'week';
      } else if (_selectedFilter == _filterYearly) {
        period = 'year';
      } else {
        period = 'month'; // default monthly
      }

      print('═══════════════════════════════════════');
      print('🔵 Loading current user rankings');
      print('   Filter: $_selectedFilter');
      print('   Period: $period');
      print('═══════════════════════════════════════');

      // Load current user rankings using the new endpoint
      final response = await activityProvider.loadCurrentUserRankings(
        period: period,
        forceRefresh: true,
      );

      if (response != null && response.data.isNotEmpty) {
        // Use the first item directly (backend already returns current user's ranking)
        final currentUserRanking = response.data.first;

        setState(() {
          _currentUserProductivityRank = currentUserRanking.productivityRanking;
          _currentUserActivityRank = currentUserRanking.activityRanking;
          _currentUserProductivityTotal = currentUserRanking.totalAsn;
          _currentUserActivityTotal = currentUserRanking.totalAsn;
        });

        print('✅ Productivity: Rank ${currentUserRanking.productivityRanking} / ${currentUserRanking.totalAsn}');
        print('✅ Activity: Rank ${currentUserRanking.activityRanking} / ${currentUserRanking.totalAsn}');
      } else {
        print('⚠️ No ranking data received (data is null or empty)');
        // Reset rankings to show "-" when there's no data
        setState(() {
          _currentUserProductivityRank = null;
          _currentUserActivityRank = null;
          _currentUserProductivityTotal = null;
          _currentUserActivityTotal = null;
        });
      }

      setState(() {
        _isLoadingRankings = false;
      });

      print('✅ Current user rankings loaded successfully');
    } catch (e, stackTrace) {
      print('❌ Error loading current user rankings: $e');
      print('Stack trace: $stackTrace');
      setState(() {
        _isLoadingRankings = false;
      });
    }
  }

  List<ActivityModel> _getFilteredActivities(
      List<ActivityModel> allActivities,
      String filter,
      ) {
    final today = ActivityModel.witaWorkDate(DateTime.now());
    final start = _getStartTimeByFilter(filter, today);
    final filtered = allActivities.where((activity) {
      return !activity.workDate.isBefore(start) && !activity.workDate.isAfter(today);
    }).toList();

    return _sortActivitiesByStatus(filtered);
  }

  DateTime _getStartTimeByFilter(String filter, DateTime now) {
    switch (filter) {
      case _filterMonthly:
        return DateTime.utc(now.year, now.month, 1);
      case _filterYearly:
        return DateTime.utc(now.year, 1, 1);
      default:
        return DateTime.utc(now.year, now.month, 1);
    }
  }

  List<ActivityModel> _sortActivitiesByStatus(List<ActivityModel> activities) {
    final inProgress = activities
        .where((a) => a.status == ActivityStatus.inProgress)
        .toList()
        .reversed
        .toList();
    final done =
    activities.where((a) => a.status == ActivityStatus.done).toList().reversed.toList();
    return [...inProgress, ...done];
  }

  void _onFilterChanged(String filter) {
    setState(() {
      _selectedFilter = filter;
      _currentPage = 1;
    });

    // Map filter to period parameter for /dashboard/rankings
    String period;
    if (filter == _filterWeekly) {
      period = 'week';
    } else if (filter == _filterYearly) {
      period = 'year';
    } else {
      period = 'month'; // default monthly
    }

    print('═══════════════════════════════════════');
    print('🔄 FILTER CHANGED');
    print('   Filter: $filter');
    print('   Period: $period');
    print('   Force refresh: true');
    print('═══════════════════════════════════════');

    // Reload current user rankings with new filter
    _loadCurrentUserRankings();
  }

  void _onLoadMore() {
    setState(() => _currentPage += 1);
  }

  @override
  Widget build(BuildContext context) {
    // Use context.read for providers that don't change during the session
    final authProvider = context.read<AuthProvider>();
    final validatorProvider = context.read<ValidatorProvider>();
    final asnProvider = context.read<AsnProvider>();
    // Only watch ActivityProvider — it's the only one that updates during session
    final activityProvider = context.watch<ActivityProvider>();

    final asnType = (asnProvider.assessmentType ?? '').trim().toUpperCase();
    final jobType = authProvider.userJobType.trim().toUpperCase();
    final isAssessor = (asnType == 'ASSESS' ||
        asnType == 'ASSESS_AND_ASSESSED' ||
        jobType == 'ASSESS' ||
        jobType == 'ASSESS_AND_ASSESSED' ||
        validatorProvider.assignees.isNotEmpty);

    final allActivities = activityProvider.activities;
    final displayList = _getFilteredActivities(allActivities, _selectedFilter);
    final pagedList = displayList.take(_currentPage * _pageSize).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: refreshDashboard,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(authProvider.userName, asnProvider.assessmentType, isAssessor),
              const SizedBox(height: 16),
              ProductivityCard(productivity: _monthlyProductivity),
              const PresensiCard(),
              const SizedBox(height: 20),
              _buildTimeFilter(),
              const SizedBox(height: 20),
              _buildStatsGrid(),
              const SizedBox(height: 24),
              _buildActivitySection(displayList, pagedList),
              const SizedBox(height: 24),
              // Show Verifikator dashboard only to assessor users (ASN role or user job type)
              if (isAssessor) _buildVerifikatorSection(validatorProvider.assignees, validatorProvider.loading),
            ],
          ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(String? userName, String? assessmentType, bool isAssessor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Selamat Datang!", style: AppTextStyles.bodySmall),
              Text(
                userName ?? '-',
                style: AppTextStyles.h2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        Row(
          children: [
            if (isAssessor)
              IconButton(
                icon: const Icon(Icons.verified, color: AppColors.primaryBlue),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => VerificationListScreen(
                        subordinate: false,
                      ),
                    ),
                  );
                },
              ),
            // IconButton(
            //   icon: const Icon(Icons.notifications_none, color: AppColors.primaryBlue),
            //   onPressed: () {},
            // ),
          ],
        ),
      ],
    );
  }

  Widget _buildTimeFilter() {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.primaryBlue),
          borderRadius: BorderRadius.circular(20),
          color: Colors.white,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildFilterTab(_filterWeekly),
            _buildFilterTab(_filterMonthly),
            _buildFilterTab(_filterYearly),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterTab(String label) {
    final isSelected = _selectedFilter == label;
    return GestureDetector(
      onTap: () => _onFilterChanged(label),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.primaryBlue,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  String _formatRank({int? rank, int? total}) {
    final r = rank?.toString() ?? '-';
    final t = total?.toString() ?? '-';
    return '$r / $t';
  }

  Widget _buildStatsGrid() {
    return Consumer<ActivityProvider>(
      builder: (context, activityProvider, child) {
        final isLoading = activityProvider.isLoadingDashboardRankings || _isLoadingRankings;

        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          childAspectRatio: 1.6,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          children: [
            StatCard(
              label: "Ranking Produktivitas",
              value: _formatRank(rank: _currentUserProductivityRank, total: _currentUserProductivityTotal),
              valueColor: AppColors.yellowText,
              icon: Icons.star,
              iconBgColor: AppColors.yellowText,
              isLoading: isLoading,
            ),
            StatCard(
              label: "Ranking Aktivitas",
              value: _formatRank(rank: _currentUserActivityRank, total: _currentUserActivityTotal),
              valueColor: AppColors.green,
              icon: Icons.check,
              iconBgColor: AppColors.green,
              isLoading: isLoading,
            ),
          ],
        );
      },
    );
  }

  Widget _buildActivitySection(
      List<ActivityModel> displayList,
      List<ActivityModel> pagedList,
      ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Aktivitas Terkini", style: AppTextStyles.h3),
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
          if (displayList.length > pagedList.length)
            _buildLoadMoreButton(),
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
      child: TextButton(
        onPressed: _onLoadMore,
        child: const Text('Load more'),
      ),
    );
  }

  Widget _buildActivityItem(ActivityModel activity) {
    final isDone = activity.status == ActivityStatus.done;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDone ? Colors.white : const Color(0xFFE3F2FD),
        borderRadius: BorderRadius.circular(12),
        border: isDone ? Border.all(color: Colors.grey.shade200) : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: _buildActivityInfo(activity),
          ),
          _buildActionButton(activity, isDone),
        ],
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
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (activity.isLate) ...[
          const SizedBox(height: 6),
          const LateBadge(),
        ],
      ],
    );
  }

  Widget _buildActionButton(ActivityModel activity, bool isDone) {
    return ElevatedButton(
      onPressed: isDone ? null : () => _navigateToActivityForm(activity.id, readOnly: false, finish: true),
      style: ElevatedButton.styleFrom(
        backgroundColor: isDone ? AppColors.green : AppColors.orange,
        disabledBackgroundColor: AppColors.green,
        foregroundColor: Colors.white,
        disabledForegroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      child: Text(
        isDone ? 'Selesai' : 'Selesaikan',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildVerifikatorSection(List<VerificationStatusModel> assignees, bool isLoading) {
    final totalPages = assignees.isEmpty ? 1 : (assignees.length / _pageSize).ceil();
    // Clamp current page if the list shrank since last build.
    final currentPage = _currentVerifikatorPage.clamp(1, totalPages);
    final startIndex = (currentPage - 1) * _pageSize;
    final endIndex = (startIndex + _pageSize).clamp(0, assignees.length);
    final pageItems = assignees.isEmpty
        ? const <VerificationStatusModel>[]
        : assignees.sublist(startIndex, endIndex);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Dashboard Verifikator", style: AppTextStyles.h3),
        const SizedBox(height: 12),
        if (isLoading)
          const Center(child: CircularProgressIndicator())
        else
          if (assignees.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Text(
                    "Tidak ada verifikasi", style: AppTextStyles.bodySmall),
              ),
            )
          else ...[
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: pageItems.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final assignee = pageItems[index];
                return VerifikatorCard(
                  name: '${assignee.name ?? '-'} - ${assignee.jobTitle ?? '-'}',
                  // productivity: assignee.productivityRate ?? 0.0,
                  onTap: () => _navigateToAssigneeActivities(assignee),
                );
              },
            ),
            if (totalPages > 1) ...[
              const SizedBox(height: 16),
              _buildVerifikatorPagination(currentPage, totalPages),
            ],
          ],
      ],
    );
  }

  Widget _buildVerifikatorPagination(int currentPage, int totalPages) {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildPaginationArrow(
            icon: Icons.chevron_left,
            enabled: currentPage > 1,
            onTap: () => setState(() => _currentVerifikatorPage = currentPage - 1),
          ),
          const SizedBox(width: 4),
          ..._pageNumbers(currentPage, totalPages).map((entry) {
            if (entry == null) {
              return const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text('…'),
              );
            }
            return _buildPaginationNumber(
              page: entry,
              isActive: entry == currentPage,
              onTap: () => setState(() => _currentVerifikatorPage = entry),
            );
          }),
          const SizedBox(width: 4),
          _buildPaginationArrow(
            icon: Icons.chevron_right,
            enabled: currentPage < totalPages,
            onTap: () => setState(() => _currentVerifikatorPage = currentPage + 1),
          ),
        ],
      ),
    );
  }

  // Returns visible page numbers with `null` entries representing ellipses.
  // Shows: first, last, current ±1, with gaps elided.
  List<int?> _pageNumbers(int current, int total) {
    if (total <= 7) {
      return [for (var i = 1; i <= total; i++) i];
    }
    final pages = <int?>{1, total, current - 1, current, current + 1};
    final sorted = pages
        .where((p) => p != null && p >= 1 && p <= total)
        .cast<int>()
        .toList()
      ..sort();
    final result = <int?>[];
    for (var i = 0; i < sorted.length; i++) {
      result.add(sorted[i]);
      if (i < sorted.length - 1 && sorted[i + 1] - sorted[i] > 1) {
        result.add(null);
      }
    }
    return result;
  }

  Widget _buildPaginationArrow({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          border: Border.all(
            color: enabled ? AppColors.primary : Colors.grey.shade300,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          icon,
          size: 18,
          color: enabled ? AppColors.primary : Colors.grey,
        ),
      ),
    );
  }

  Widget _buildPaginationNumber({
    required int page,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        onTap: isActive ? null : onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isActive ? AppColors.primary : Colors.transparent,
            border: Border.all(
              color: isActive ? AppColors.primary : Colors.grey.shade300,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '$page',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isActive ? Colors.white : AppColors.primary,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _navigateToAssigneeActivities(VerificationStatusModel assignee) async {
    // Validate that we have an asnId
    if (assignee.asnId == null || assignee.asnId!.isEmpty) {
      NotificationService.showError('ID ASN tidak tersedia');
      return;
    }

    // Determine effective id to pass: prefer userId, otherwise use asnId
    final effectiveId = (assignee.userId != null && assignee.userId!.isNotEmpty) ? assignee.userId! : assignee.asnId!;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AssigneeActivitiesScreen(
          assigneeName: assignee.name ?? 'Unknown',
          jobTitle: assignee.jobTitle,
          productivity: '${assignee.productivityRate?.toStringAsFixed(1) ?? '0.0'}%',
          asnId: assignee.asnId!,
          userId: effectiveId,
        ),
      ),
    );
  }

  bool _checkingActivitySchedule = false;

  Future<void> _navigateToActivityForm(String activityId, {required bool readOnly, bool finish = false}) async {
    var isLate = false;
    if (finish) {
      if (_checkingActivitySchedule) return;
      _checkingActivitySchedule = true;
      try {
        final provider = context.read<ActivityProvider>();
        final id = provider.getActivityById(activityId)?.serverId ?? activityId;
        final timing = await provider.getActivityScheduleContext(id);
        if (!mounted) return;
        if (timing['canFinish'] != true) {
          NotificationService.showError(timing['message'] as String? ?? 'Aktivitas belum bisa diselesaikan.');
          return;
        }
        isLate = timing['isLate'] == true;
      } catch (_) {
        if (mounted) NotificationService.showError('Jadwal belum bisa dicek. Coba lagi.');
        return;
      } finally {
        _checkingActivitySchedule = false;
      }
    }

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ActivityFormScreen(
          activityId: activityId,
          isEditMode: !finish,
          isLateCompletion: isLate,
          readOnly: readOnly,
        ),
      ),
    );
  }
}

