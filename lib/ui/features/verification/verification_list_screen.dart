import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../../logic/activity_provider.dart';
import '../../../data/models/validator_activity_model.dart';
import 'assignee_activities_screen.dart';
import '../../../core/services/notification_service.dart';
import '../../../data/repositories/asn_repository.dart';
import '../../../data/services/api_service.dart';

class VerificationListScreen extends StatefulWidget {
  final bool subordinate;

  const VerificationListScreen({
    super.key,
    required this.subordinate,
  });

  @override
  State<VerificationListScreen> createState() => _VerificationListScreenState();
}

class _VerificationListScreenState extends State<VerificationListScreen> {
  static const int _pageSize = 5;
  static const int _activitiesPerCard = 10;

  List<_VerificationItem> _items = [];
  bool _isLoading = true;
  String? _errorMessage;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _fetchActivities();
  }

  Future<void> _fetchActivities() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _items = [];
      _currentPage = 1;
    });

    try {
      final activityProvider = context.read<ActivityProvider>();

      // Step 1: Fetch assignees first (fast, ~1-2s)
      debugPrint('📥 Fetching assignees...');
      final assignees = await activityProvider.getValidatorAssignees();
      debugPrint('✅ Fetched ${assignees.length} assignees');

      // Step 2: Build initial items with empty activities (UI shows immediately)
      final Map<String, double> productivityMap = {};
      final Map<String, String> asnIdMap = {};
      final Map<String, String?> jobTitleMap = {};
      final Map<String, String?> userIdMap = {};

      for (var assignee in assignees) {
        if (assignee.name != null) {
          productivityMap[assignee.name!] = assignee.productivityRate ?? 0.0;
          jobTitleMap[assignee.name!] = assignee.jobTitle;
          if (assignee.asnId != null) {
            asnIdMap[assignee.name!] = assignee.asnId!;
          }
          userIdMap[assignee.name!] = assignee.userId;
        }
      }

      // Create initial items with empty activities — UI renders immediately
      final List<_VerificationItem> items = [];
      for (var assignee in assignees) {
        final assigneeName = assignee.name ?? 'Unknown User';
        final productivityRate = productivityMap[assigneeName] ?? 0.0;
        items.add(_VerificationItem(
          name: assigneeName,
          jobTitle: jobTitleMap[assigneeName],
          productivity: '${productivityRate.toStringAsFixed(0)}%',
          date: '',
          tasks: [],
          asnId: asnIdMap[assigneeName],
          userId: userIdMap[assigneeName],
          activities: [],
        ));
      }

      setState(() {
        _items = items;
        _isLoading = false;
      });

      // Step 3: Load activities progressively in background (non-blocking)
      _loadActivitiesBackground(assignees, activityProvider);
    } catch (e) {
      setState(() {
        _errorMessage = 'Gagal memuat data: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadActivitiesBackground(
    List<dynamic> assignees,
    ActivityProvider activityProvider,
  ) async {
    // Launch all fetch requests in parallel, but update UI as each completes
    final futures = <Future<void>>[];

    for (var assignee in assignees) {
      futures.add(_loadSingleAssigneeActivities(assignee, activityProvider));
    }

    await Future.wait(futures, eagerError: false);
    debugPrint('🎯 All assignee activities loaded');
  }

  Future<void> _loadSingleAssigneeActivities(
    dynamic assignee,
    ActivityProvider activityProvider,
  ) async {
    try {
      debugPrint('📥 Loading activities for: ${assignee.name}');

      List<ValidatorActivityModel> validatorActivities = [];
      String? effectiveUserId = assignee.userId;

      if (assignee.userId != null && assignee.userId!.isNotEmpty) {
        validatorActivities = await activityProvider.getActivitiesForAssignee(
          userId: assignee.userId!,
          limit: 500,
        );
      } else if (assignee.asnId != null && assignee.asnId!.isNotEmpty) {
        debugPrint('ℹ️ userId missing, resolving from asnId: ${assignee.asnId}');
        String? resolvedUserId;
        try {
          final asnRepo = AsnRepository(ApiService());
          final asn = await asnRepo.getAsnById(assignee.asnId!);
          final meta = asn.metadata ?? {};

          if (meta['userId'] != null) {
            resolvedUserId = meta['userId'].toString();
          } else if (meta['user'] is Map && meta['user']['id'] != null) {
            resolvedUserId = meta['user']['id'].toString();
          } else if (meta['accountId'] != null) {
            resolvedUserId = meta['accountId'].toString();
          } else if (meta['user_id'] != null) {
            resolvedUserId = meta['user_id'].toString();
          }
        } catch (e) {
          debugPrint('❌ Failed to fetch ASN for ${assignee.asnId}: $e');
        }

        if (resolvedUserId != null && resolvedUserId.isNotEmpty) {
          effectiveUserId = resolvedUserId;
          validatorActivities = await activityProvider.getActivitiesForAssignee(
            userId: resolvedUserId,
            limit: 500,
          );
        } else {
          effectiveUserId = assignee.asnId;
          validatorActivities = await activityProvider.getActivitiesForAssignee(
            userId: assignee.asnId!,
            limit: 500,
          );
        }
      }

      // Update UI immediately when this assignee's data arrives
      if (mounted) {
        setState(() {
          final idx = _items.indexWhere((item) => item.name == (assignee.name ?? 'Unknown User'));
          if (idx != -1) {
            final oldItem = _items[idx];
            final userName = oldItem.name;
            final productivityRate = _items[idx].productivity.isNotEmpty
                ? double.tryParse(_items[idx].productivity.replaceAll('%', '')) ?? 0.0
                : 0.0;

            // Sort by startTime descending so "newest" is deterministic, then
            // keep only the most recent N for the card preview. The full list
            // remains in `validatorActivities` for downstream screens.
            final sortedActivities = [...validatorActivities]
              ..sort((a, b) => b.startTime.compareTo(a.startTime));
            final recentActivities = sortedActivities.take(_activitiesPerCard).toList();

            final mostRecentDate = recentActivities.isNotEmpty
                ? DateFormat('dd MMM yyyy').format(recentActivities.first.startTime)
                : '';

            final tasks = recentActivities.map((activity) {
              return _TaskRow(
                id: activity.id,
                title: activity.title,
                date: DateFormat('dd MMM yyyy HH:mm').format(activity.startTime),
                status: _parseStatus(activity.status.name),
              );
            }).toList();

            _items[idx] = _VerificationItem(
              name: userName,
              jobTitle: oldItem.jobTitle,
              productivity: oldItem.productivity,
              date: mostRecentDate,
              tasks: tasks,
              asnId: oldItem.asnId,
              userId: effectiveUserId,
              activities: validatorActivities,
            );
          }
        });
        debugPrint('✅ Updated UI for: ${assignee.name} (${validatorActivities.length} activities)');
      }
    } catch (e) {
      debugPrint('❌ Error loading activities for ${assignee.name}: $e');
    }
  }

  _TaskStatus _parseStatus(String? status) {
    switch (status?.toLowerCase()) {
      case 'done':
      case 'completed':
      case 'approved':
        return _TaskStatus.done;
      case 'rejected':
        return _TaskStatus.error;
      case 'inverification':
      case 'in_verification':
      case 'pending':
        return _TaskStatus.warn;
      case 'inprogress':
      case 'in_progress':
        return _TaskStatus.warn;
      default:
        return _TaskStatus.warn;
    }
  }

  void _refreshActivities() {
    _fetchActivities();
  }

  Widget _buildPaginatedList() {
    final totalPages = _items.isEmpty ? 1 : (_items.length / _pageSize).ceil();
    // Clamp current page in case the list shrank since last build.
    final currentPage = _currentPage.clamp(1, totalPages);
    final startIndex = (currentPage - 1) * _pageSize;
    final endIndex = (startIndex + _pageSize).clamp(0, _items.length);
    final pageItems = _items.sublist(startIndex, endIndex);

    return RefreshIndicator(
      onRefresh: () async => _fetchActivities(),
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          for (var i = 0; i < pageItems.length; i++) ...[
            RepaintBoundary(child: _VerificationCard(item: pageItems[i])),
            if (i < pageItems.length - 1) const SizedBox(height: 12),
          ],
          if (totalPages > 1) ...[
            const SizedBox(height: 16),
            _buildPaginationBar(currentPage, totalPages),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildPaginationBar(int currentPage, int totalPages) {
    const accent = Color(0xFFFFA000);
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PaginationArrow(
            icon: Icons.chevron_left,
            accent: accent,
            enabled: currentPage > 1,
            onTap: () => setState(() => _currentPage = currentPage - 1),
          ),
          const SizedBox(width: 4),
          ..._pageNumbers(currentPage, totalPages).map((entry) {
            if (entry == null) {
              return const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text('…'),
              );
            }
            return _PaginationNumber(
              page: entry,
              accent: accent,
              isActive: entry == currentPage,
              onTap: () => setState(() => _currentPage = entry),
            );
          }),
          const SizedBox(width: 4),
          _PaginationArrow(
            icon: Icons.chevron_right,
            accent: accent,
            enabled: currentPage < totalPages,
            onTap: () => setState(() => _currentPage = currentPage + 1),
          ),
        ],
      ),
    );
  }

  // Returns visible page numbers with `null` entries representing ellipses.
  // Shows first, last, current ±1; gaps elided to keep the bar compact.
  List<int?> _pageNumbers(int current, int total) {
    if (total <= 7) {
      return [for (var i = 1; i <= total; i++) i];
    }
    final pages = <int>{1, total, current - 1, current, current + 1}
        .where((p) => p >= 1 && p <= total)
        .toList()
      ..sort();
    final result = <int?>[];
    for (var i = 0; i < pages.length; i++) {
      result.add(pages[i]);
      if (i < pages.length - 1 && pages[i + 1] - pages[i] > 1) {
        result.add(null);
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF1E9),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 20),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Verifikasi',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  SizedBox(height: 6),
                  Text('Dashboard Verifikator',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  SizedBox(height: 12),
                ],
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _errorMessage != null
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(_errorMessage!,
                                  style: const TextStyle(fontSize: 14, color: Colors.red),
                                  textAlign: TextAlign.center),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: _fetchActivities,
                                child: const Text('Coba Lagi'),
                              ),
                            ],
                          ),
                        )
                      : _items.isEmpty
                          ? const Center(
                              child: Text('No activities found'))
                          : _buildPaginatedList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _VerificationCard extends StatelessWidget {
  final _VerificationItem item;

  const _VerificationCard({required this.item});

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFFFFA000);
    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: accent, width: 1.4),
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              offset: Offset(0, 2),
              blurRadius: 6,
            )
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: '${item.name} - ',
                          style: const TextStyle(
                            color: Colors.black87,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        TextSpan(
                          text: item.jobTitle ?? '-',
                          style: const TextStyle(
                            color: Colors.black87,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Icon(Icons.person_outline, color: accent, size: 22),
              ],
            ),
            const SizedBox(height: 4),
            // Row(
            //   children: [
            //     const Text('Nilai Produktivitas ',
            //         style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400)),
            //     Text(item.productivity,
            //         style: const TextStyle(
            //             color: Color(0xFFD35400),
            //             fontSize: 12,
            //             fontWeight: FontWeight.w700)),
            //   ],
            // ),
            const SizedBox(height: 8),
            if (item.date.isNotEmpty)
              Text(item.date,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            if (item.date.isNotEmpty)
              const SizedBox(height: 8),
            if (item.tasks.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'Tidak ada aktivitas',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.black54,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              )
            else
              ...item.tasks
                  .map(
                    (t) => Padding(
                  padding: const EdgeInsets.only(top: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.date,
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.black54,
                                  fontWeight: FontWeight.w500)),
                          const SizedBox(height: 2),
                          Text(t.title,
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                    _StatusIcon(status: t.status),
                  ],
                ),
              ),
            ).toList(),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () async {
                  // Validate that we have either a userId or asnId
                  if ((item.userId == null || item.userId!.isEmpty) && (item.asnId == null || item.asnId!.isEmpty)) {
                    NotificationService.showError('ID pengguna / ASN tidak tersedia');
                    return;
                  }

                  // Navigate to assignee activities screen; prefer userId when available
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AssigneeActivitiesScreen(
                        assigneeName: item.name,
                        jobTitle: item.jobTitle,
                        productivity: item.productivity,
                        asnId: item.asnId ?? '',
                        userId: item.userId,
                      ),
                    ),
                  );

                  // Refresh if action was taken
                  if (result == true && context.mounted) {
                    // Find the parent state and trigger refresh
                    context.findAncestorStateOfType<_VerificationListScreenState>()?._refreshActivities();
                  }
                },
                child: const Text('Selengkapnya',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  final _TaskStatus status;
  const _StatusIcon({required this.status});

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case _TaskStatus.done:
        return const CircleAvatar(
          radius: 11,
          backgroundColor: Colors.green,
          child: Icon(Icons.check, size: 14, color: Colors.white),
        );
      case _TaskStatus.error:
        return const CircleAvatar(
          radius: 11,
          backgroundColor: Color(0xFFE53935),
          child: Icon(Icons.close, size: 14, color: Colors.white),
        );
      case _TaskStatus.warn:
        return const CircleAvatar(
          radius: 11,
          backgroundColor: Color(0xFFFBC02D),
          child: Icon(Icons.priority_high, size: 16, color: Colors.white),
        );
    }
  }
}

class _VerificationItem {
  final String name;
  final String? jobTitle;
  final String productivity;
  final String date;
  final List<_TaskRow> tasks;
  final String? asnId;
  final String? userId;
  final List<ValidatorActivityModel> activities;

  const _VerificationItem({
    required this.name,
    this.jobTitle,
    required this.productivity,
    required this.date,
    required this.tasks,
    this.asnId,
    this.userId,
    required this.activities,
  });
}

class _TaskRow {
  final String id;
  final String title;
  final String date;
  final _TaskStatus status;

  const _TaskRow({
    required this.id,
    required this.title,
    required this.date,
    required this.status,
  });
}

enum _TaskStatus { done, error, warn }

class _PaginationArrow extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final bool enabled;
  final VoidCallback onTap;

  const _PaginationArrow({
    required this.icon,
    required this.accent,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          border: Border.all(
            color: enabled ? accent : Colors.grey.shade300,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          icon,
          size: 18,
          color: enabled ? accent : Colors.grey,
        ),
      ),
    );
  }
}

class _PaginationNumber extends StatelessWidget {
  final int page;
  final Color accent;
  final bool isActive;
  final VoidCallback onTap;

  const _PaginationNumber({
    required this.page,
    required this.accent,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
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
            color: isActive ? accent : Colors.transparent,
            border: Border.all(
              color: isActive ? accent : Colors.grey.shade300,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '$page',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isActive ? Colors.white : accent,
            ),
          ),
        ),
      ),
    );
  }
}
