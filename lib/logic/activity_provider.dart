import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../core/config/app_config.dart';
import '../data/models/activity_model.dart';
import '../data/models/validator_activity_model.dart';
import '../data/models/verification_status_model.dart';
import '../data/models/workplan_model.dart';
import '../data/models/ranking_model.dart';
import '../data/repositories/activity_repository.dart';
import '../data/services/api_service.dart';

class RankingItem {
  final String userId;
  final String name;
  final int completedCount;
  final double score;
  final int rank;

  const RankingItem({
    required this.userId,
    required this.name,
    required this.completedCount,
    required this.score,
    required this.rank,
  });
}

enum RankingPeriodType { weekly, monthly, yearly, custom }

class ActivityProvider extends ChangeNotifier {
  // --- DEPENDENCIES ---
  final ActivityRepository _repository;

  ActivityProvider() : _repository = ActivityRepository(ApiService()) {
    // Attempt to load activities on startup
    loadActivities();
    fetchUserLocation();
    // constructor
  }

  // --- LOCATION SECTION ---
  String _currentAddress = "Mencari lokasi...";
  Position? _currentPosition;
  bool _isLocationFetched = false;

  String get currentAddress => _currentAddress;
  Position? get currentPosition => _currentPosition;

  // --- ACTIVITY DATA SECTION (MY ACTIVITIES) ---
  List<ActivityModel> _activities = [];
  bool _isLoading = false;
  String? _error;
  Map<String, dynamic>? _activityStats;
  Map<String, dynamic>? _activityRanking;
  Map<String, dynamic>? _dashboardRankings;

  // --- RANKING FILTER SECTION ---
  String _rankingPeriod = 'monthly'; // 'weekly', 'monthly', 'yearly'
  Map<String, Map<String, dynamic>> _rankingCache = {}; // Cache rankings by period
  bool _isLoadingRanking = false;
  bool _isLoadingDashboardRankings = false;
  String? _dashboardRankingsError;
  final Map<String, dynamic> _dashboardRankingsCache = {};

  // Getter for current ranking period
  String get currentRankingPeriod => _rankingPeriod;

  // --- VALIDATOR DATA SECTION (OTHERS' ACTIVITIES) ---
  List<ActivityModel> _validatorActivities = []; // ✅ Separated list

  // --- WORKPLAN DATA SECTION ---
  List<WorkPlanModel> _workplans = [];
  bool _isWorkplansLoading = false;
  String? _workplansError;

  // --- GETTERS ---
  List<ActivityModel> get activities => List.unmodifiable(_activities);
  List<ActivityModel> get validatorActivities => List.unmodifiable(_validatorActivities);
  bool get isLoading => _isLoading;
  String? get error => _error;
  Map<String, dynamic>? get activityStats => _activityStats;
  Map<String, dynamic>? get activityRanking => _activityRanking;
  Map<String, dynamic>? get dashboardRankings => _dashboardRankings;
  List<Map<String, dynamic>> get dashboardRankingItems =>
      List<Map<String, dynamic>>.from(_dashboardRankings?['data'] ?? const []);
  List<WorkPlanModel> get workplans => List.unmodifiable(_workplans);
  bool get isWorkplansLoading => _isWorkplansLoading;
  String? get workplansError => _workplansError;
  String get rankingPeriod => _rankingPeriod;
  bool get isLoadingRanking => _isLoadingRanking;
  bool get isLoadingDashboardRankings => _isLoadingDashboardRankings;
  String? get dashboardRankingsError => _dashboardRankingsError;

  // Getters for filtered activities (My Activities)
  List<ActivityModel> get todayActivities {
    final now = DateTime.now();
    return _activities.where((a) {
      return a.startTime.year == now.year &&
          a.startTime.month == now.month &&
          a.startTime.day == now.day;
    }).toList().reversed.toList();
  }

  List<ActivityModel> get inProgressActivities {
    return _activities
        .where((a) => a.status == ActivityStatus.inProgress)
        .toList();
  }

  List<ActivityModel> get completedActivities {
    return _activities
        .where((a) => a.status == ActivityStatus.done)
        .toList();
  }

  List<ActivityModel> getActivitiesByWorkPlan(String workPlanId) {
    return _activities
        .where((a) => a.workPlanId == workPlanId)
        .toList()
        .reversed
        .toList();
  }

  // ---------------------------------------------------------------------------
  // 1. LOCATION LOGIC
  // ---------------------------------------------------------------------------

  Future<void> fetchUserLocation() async {
    if (_isLocationFetched) return;

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _currentAddress = "GPS Nonaktif";
        notifyListeners();
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _currentAddress = "Izin Lokasi Ditolak";
          notifyListeners();
          return;
        }
      }

      _currentPosition = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
      );

      List<Placemark> placemarks = await placemarkFromCoordinates(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
      );

      if (placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        String address = "${place.subLocality}, ${place.locality}, ${place.administrativeArea}";
        _currentAddress = address.replaceAll(RegExp(r'^, | ,'), '').trim();
        _isLocationFetched = true;
        notifyListeners();
      }
    } catch (e) {
      _currentAddress = "Gagal memuat lokasi";
      notifyListeners();
    }
  }

  String? getLocationString() {
    if (_currentPosition != null) {
      return "${_currentPosition!.latitude},${_currentPosition!.longitude}";
    }
    return null;
  }

  /// Fetches a fresh GPS reading at the moment of the call (does NOT use the
  /// session-cached `_currentPosition`). Used by clock-in so the recorded
  /// coordinates reflect where the user actually was when they entered the
  /// activity — accountability requires real-time capture, not app-launch
  /// staleness.
  ///
  /// Throws [StateError] with a user-facing Indonesian message when GPS is
  /// off, permission is denied, or the device cannot produce a fix in time.
  Future<Position> captureCurrentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('Aktifkan GPS untuk memulai aktivitas');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw StateError('Izinkan akses lokasi untuk memulai aktivitas');
    }
    if (permission == LocationPermission.deniedForever) {
      throw StateError(
        'Izin lokasi diblokir permanen. Aktifkan dari pengaturan aplikasi.',
      );
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      // Refresh the session cache so other UI surfaces benefit too.
      _currentPosition = position;
      return position;
    } on TimeoutException {
      throw StateError('Sinyal GPS lemah. Pindah ke area terbuka lalu coba lagi.');
    }
  }

  // ---------------------------------------------------------------------------
  // 2. MY ACTIVITY LOGIC
  // ---------------------------------------------------------------------------

  Future<void> loadActivities({
    int? page,
    int? limit,
    String? workPlanId,
    String? dateFrom,
    String? dateTo,
    String? status,
    String? userId,
    String? asnId,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // Use the raw fetch so we include in-progress activities in the UI.
      _activities = await _repository.getAllActivitiesRaw(
        page: page,
        limit: limit,
        workPlanId: workPlanId,
        dateFrom: dateFrom,
        dateTo: dateTo,
        status: status,
        userId: userId,
        asnId: asnId,
      );
    } catch (e) {
      _error = "Error loading activities: $e";
      print(_error);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Loads the COMPLETE personal activity list by paging through the backend.
  ///
  /// Unlike [loadActivities] (which fetches a single page — used for the fast
  /// initial login load), this keeps requesting pages until the list is
  /// exhausted, so the UI shows every activity instead of only the server's
  /// default first page (the cause of the "stuck at 20" bug).
  Future<void> loadAllActivities({
    String? workPlanId,
    String? dateFrom,
    String? dateTo,
    String? status,
    String? userId,
    String? asnId,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _activities = await collectAllActivities(
        (page) => _repository.getAllActivitiesRaw(
          page: page,
          limit: AppConfig.activityFetchPageSize,
          workPlanId: workPlanId,
          dateFrom: dateFrom,
          dateTo: dateTo,
          status: status,
          userId: userId,
          asnId: asnId,
        ),
        maxPages: AppConfig.activityMaxPages,
      );
    } catch (e) {
      _error = "Error loading activities: $e";
      print(_error);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Repeatedly calls [fetchPage] (1-indexed) and accumulates the results until
  /// the list is exhausted. The "full page size" is discovered from the first
  /// response, so this terminates correctly whether the backend honours a large
  /// `limit` or caps it (e.g. at 20): paging stops on the first short page.
  ///
  /// Items are de-duplicated by id. This also makes the offline path — where
  /// the repository returns the entire local list on every call regardless of
  /// `page` — stop after the second call (which adds nothing new) instead of
  /// looping. [maxPages] is a hard backstop against a misbehaving backend.
  @visibleForTesting
  static Future<List<ActivityModel>> collectAllActivities(
    Future<List<ActivityModel>> Function(int page) fetchPage, {
    int maxPages = 50,
  }) async {
    final all = <ActivityModel>[];
    final seenIds = <String>{};
    int? fullPageSize;
    var page = 1;
    while (page <= maxPages) {
      final batch = await fetchPage(page);
      if (batch.isEmpty) break;

      var added = 0;
      for (final activity in batch) {
        if (seenIds.add(activity.id)) {
          all.add(activity);
          added++;
        }
      }
      if (added == 0) break; // overlapping/repeated page (e.g. offline) -> done

      fullPageSize ??= batch.length;
      if (batch.length < fullPageSize) break; // short page -> last page reached
      page++;
    }
    return all;
  }

  Future<void> loadActivityStats() async {
    try {
      _activityStats = await _repository.getActivityStats();
      notifyListeners();
    } catch (e) {
      print("Error loading stats: $e");
    }
  }

  Future<void> loadActivityRanking({String period = 'monthly', bool forceRefresh = false}) async {
    try {
      _isLoadingRanking = true;
      _rankingPeriod = period;
      notifyListeners();

      // Check cache first (skip if forceRefresh)
      if (!forceRefresh && _rankingCache.containsKey(period)) {
        _activityRanking = _rankingCache[period];
        print("✅ Using cached ranking for period=$period");
        print("   Cached data: $_activityRanking");
      } else {
        // Fetch from API
        print("🔵 Fetching fresh ranking from API for period=$period (forceRefresh=$forceRefresh)");
        final ranking = await _repository.getActivityRanking(period: period);
        _activityRanking = ranking;
        _rankingCache[period] = ranking;
        print("✅ Loaded ranking from API for period=$period");
        print("   Ranking data: $ranking");
      }

      _isLoadingRanking = false;
      notifyListeners();
    } catch (e, stackTrace) {
      print("❌ Error loading ranking: $e");
      print("Stack trace: $stackTrace");
      _isLoadingRanking = false;
      notifyListeners();
    }
  }

  /// Clear all cached ranking data
  void clearRankingCache() {
    print("🗑️ Clearing ranking cache");
    _rankingCache.clear();
    _activityRanking = null;
    notifyListeners();
  }

  /// Clear dashboard ranking cache
  void clearDashboardRankingCache() {
    print("🗑️ Clearing dashboard ranking cache");
    _dashboardRankingsCache.clear();
    _dashboardRankings = null;
    _dashboardRankingsError = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // CURRENT USER RANKINGS (New endpoint - returns both rankings in one call)
  // ---------------------------------------------------------------------------

  /// Fetch current user rankings from /dashboard/rankings endpoint
  /// Returns both productivity and activity rankings in a single response
  Future<RankingResponse?> loadCurrentUserRankings({
    required String period, // 'week', 'month', 'year'
    bool forceRefresh = false,
  }) async {
    try {
      _isLoadingDashboardRankings = true;
      _dashboardRankingsError = null;
      notifyListeners();

      // Create cache key
      final cacheKey = 'currentUser_${period}';

      // Check cache first (skip if forceRefresh)
      if (!forceRefresh && _dashboardRankingsCache.containsKey(cacheKey)) {
        _dashboardRankings = _dashboardRankingsCache[cacheKey];
        print("✅ Using cached current user rankings for key=$cacheKey");
        _isLoadingDashboardRankings = false;
        notifyListeners();
        return RankingResponse.fromJson(_dashboardRankings!);
      }

      // Fetch from API
      print("🔵 Fetching current user rankings from API");
      print("   period: $period");

      final rankingData = await _repository.getCurrentUserRankings(
        period: period,
      );

      if (rankingData.isEmpty) {
        _dashboardRankingsError = 'No ranking data received';
        _isLoadingDashboardRankings = false;
        notifyListeners();
        return null;
      }

      // Log the raw response
      print("═══════════════════════════════════════");
      print("🔵 RANKING API RESPONSE");
      print("   Raw response: $rankingData");
      print("═══════════════════════════════════════");

      // Parse response
      final rankingResponse = RankingResponse.fromJson(rankingData);

      // Cache the data
      _dashboardRankings = rankingData;
      _dashboardRankingsCache[cacheKey] = rankingData;

      print("✅ Loaded current user rankings: ${rankingResponse.data.length} items");

      _isLoadingDashboardRankings = false;
      notifyListeners();

      return rankingResponse;
    } catch (e, stackTrace) {
      print("❌ Error loading current user rankings: $e");
      print("Stack trace: $stackTrace");
      _dashboardRankingsError = e.toString();
      _isLoadingDashboardRankings = false;
      notifyListeners();
      return null;
    }
  }

  /// Get activities from /activity endpoint (used for assignee activities)
  Future<List<ActivityModel>> getActivities({
    int? page,
    int? limit,
    String? workPlanId,
    String? dateFrom,
    String? dateTo,
    String? status,
    String? userId,
    String? asnId,
  }) async {
    try {
      final activities = await _repository.getActivities(
        page: page,
        limit: limit,
        workPlanId: workPlanId,
        dateFrom: dateFrom,
        dateTo: dateTo,
        status: status,
        userId: userId,
        asnId: asnId,
      );
      return activities;
    } catch (e) {
      print("Activities Load Error: $e");
      rethrow;
    }
  }

  /// Get single activity by ID from GET /activity/:id endpoint
  Future<ActivityModel?> getActivity(String id) async {
    try {
      return await _repository.getActivity(id);
    } catch (e) {
      print("Activity Load Error: $e");
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // 3. VALIDATOR LOGIC (Fixed)
  // ---------------------------------------------------------------------------

  /// ✅ FIXED: Added this method to match your UI call.
  /// Returns the list directly so FutureBuilder can use it.
  Future<List<ValidatorActivityModel>> getValidatorPendingActivities({int? limit, int? offset}) async {
    notifyListeners();

    try {
      final pending = await _repository.getValidatorPendingActivities(limit: limit, offset: offset);

      // Store in separate list so we don't overwrite your personal activities
      _validatorActivities = pending;

      return pending;
    } catch (e) {
      print("Validator Load Error: $e");
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  /// Get validator assignees with productivity rates.
  ///
  /// When [limit] is null, this auto-paginates the backend in pages of 50
  /// until a short page is returned, so callers get the full assignee list.
  /// Pass an explicit [limit] to fetch only one page.
  Future<List<VerificationStatusModel>> getValidatorAssignees({int? limit, int? offset}) async {
    try {
      if (limit != null) {
        return await _repository.getValidatorAssignees(limit: limit, offset: offset);
      }

      // Hard ceiling so a misbehaving backend can't spin forever.
      const maxPages = 50;
      const pageSize = 50;
      final collected = <VerificationStatusModel>[];
      var currentOffset = offset ?? 0;
      var pagesFetched = 0;
      while (pagesFetched < maxPages) {
        final page = await _repository.getValidatorAssignees(
          limit: pageSize,
          offset: currentOffset,
        );
        if (page.isEmpty) break;
        collected.addAll(page);
        pagesFetched += 1;
        if (page.length < pageSize) break;
        currentOffset += page.length;
      }
      return collected;
    } catch (e) {
      print("Validator Assignees Load Error: $e");
      rethrow;
    }
  }

  /// Get all validator activities with optional status filter
  Future<List<ValidatorActivityModel>> getValidatorActivities({int? limit, int? offset, String? status, String? userId, String? asnId}) async {
    try {
      final activities = await _repository.getValidatorActivities(limit: limit, offset: offset, status: status, userId: userId, asnId: asnId);
      return activities;
    } catch (e) {
      print("Validator Activities Load Error: $e");
      rethrow;
    }
  }

  /// Approve activity
  Future<bool> approveActivityAsValidator(String activityId, {String? reason}) async {
    try {
      _isLoading = true;
      notifyListeners();

      await _repository.approveActivityAsValidator(activityId, reason: reason);

      // Remove from local validator list immediately
      _validatorActivities.removeWhere((a) => a.id == activityId);

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'Error approving activity: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Reject activity
  Future<bool> rejectActivityAsValidator(String activityId, {required String reason}) async {
    try {
      _isLoading = true;
      notifyListeners();

      // Debug: log the reason received by the provider
      try {
        print('DEBUG provider.rejectActivityAsValidator: activityId=$activityId reason="$reason"');
      } catch (_) {}

      await _repository.rejectActivityAsValidator(activityId, reason: reason);

      // Remove from local list
      _validatorActivities.removeWhere((a) => a.id == activityId);

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'Error rejecting activity: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // 4. CLOCK IN / OUT LOGIC
  // ---------------------------------------------------------------------------

  Future<ActivityModel?> clockIn({
    required String title,
    required String workPlanId,
    String? description,
    String? notes,
  }) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      // Accountability requirement: capture a *fresh* GPS reading at the
      // moment of entry. Blocks clock-in if GPS is off or permission denied.
      final Position position;
      try {
        position = await captureCurrentPosition();
      } on StateError catch (e) {
        _error = e.message;
        _isLoading = false;
        notifyListeners();
        return null;
      }
      final location = '${position.latitude},${position.longitude}';

      final newActivity = await _repository.clockIn(
        title: title,
        workPlanId: workPlanId,
        description: description,
        location: location,
        notes: notes,
      );

      _activities.insert(0, newActivity);
      // Batch stats and ranking loads — notify only once at the end
      _isLoading = false;
      notifyListeners();
      await Future.wait([loadActivityStats(), loadActivityRanking(period: _rankingPeriod)]);
      return newActivity;
    } catch (e) {
      _error = "Clock In Error: $e";
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  Future<ActivityModel?> clockOut(String activityId, {String? notes}) async {
    try {
      _isLoading = true;
      notifyListeners();

      final location = getLocationString();
      final updatedActivity = await _repository.clockOut(
        activityId,
        notes: notes,
        location: location,
      );

      final index = _activities.indexWhere((a) => a.id == activityId);
      if (index != -1) {
        _activities[index] = updatedActivity;
      }
      _isLoading = false;
      notifyListeners();
      await Future.wait([loadActivityStats(), loadActivityRanking(period: _rankingPeriod)]);
      return updatedActivity;
    } catch (e) {
      _error = "Clock Out Error: $e";
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  Future<ActivityModel?> uploadEvidence(String activityId, File file) async {
    try {
      _isLoading = true;
      notifyListeners();

      final updatedActivity = await _repository.uploadEvidence(activityId, file);

      // Replace existing item by matching original id or by new id/serverId
      final index = _activities.indexWhere((a) => a.id == activityId);
      if (index != -1) {
        _activities[index] = updatedActivity;
      } else {
        final idxByNewId = _activities.indexWhere((a) => a.id == updatedActivity.id || a.serverId == updatedActivity.id);
        if (idxByNewId != -1) {
          _activities[idxByNewId] = updatedActivity;
        } else {
          // Remove any placeholder referencing this activity and insert updated one
          _activities.removeWhere((a) => a.id == activityId || a.serverId == activityId);
          _activities.insert(0, updatedActivity);
        }
      }

      _isLoading = false;
      notifyListeners();
      return updatedActivity;
    } catch (e) {
      _error = "Upload Evidence Error: $e";
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  /// Update an activity (used by activity form UI)
  Future<ActivityModel?> updateActivity(String activityId, Map<String, dynamic> updates) async {
    try {
      _isLoading = true;
      notifyListeners();

      final updated = await _repository.updateActivity(activityId, updates);

      // Try to find existing activity by local id or server id and replace it
      final idx = _activities.indexWhere((a) => a.id == activityId);
      if (idx != -1) {
        _activities[idx] = updated;
      } else {
        final idxByNewId = _activities.indexWhere((a) => a.id == updated.id || a.serverId == updated.id);
        if (idxByNewId != -1) {
          _activities[idxByNewId] = updated;
        } else {
          // If not present, insert at top
          _activities.insert(0, updated);
        }
      }

      // Refresh stats as update might affect counts
      await loadActivityStats();
      await loadActivityRanking(period: _rankingPeriod);

      _isLoading = false;
      notifyListeners();
      return updated;
    } catch (e) {
      _error = 'Update Activity Error: $e';
      print(_error);
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  /// Delete an activity (UI-level helper)
  Future<bool> deleteActivity(String activityId) async {
    try {
      _isLoading = true;
      notifyListeners();

      final success = await _repository.deleteActivity(activityId);

      if (success) {
        // Remove any local references by id or serverId
        _activities.removeWhere((a) => a.id == activityId || a.serverId == activityId);
        // Refresh stats
        await loadActivityStats();
        await loadActivityRanking(period: _rankingPeriod);
      } else {
        _error = 'Failed to delete activity on server';
      }

      _isLoading = false;
      notifyListeners();
      return success;
    } catch (e) {
      _error = 'Delete Activity Error: $e';
      print(_error);
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // 5. WORKPLAN LOGIC
  // ---------------------------------------------------------------------------

  Future<void> loadWorkPlans({int? page, int? limit, String? userId}) async {
    _isWorkplansLoading = true;
    _workplansError = null;
    notifyListeners();

    try {
      final rawData = await _repository.getWorkPlans(page: page, limit: limit, userId: userId);
      _workplans = rawData.map((json) => WorkPlanModel.fromJson(json)).toList();
    } catch (e) {
      _workplansError = e.toString();
    } finally {
      _isWorkplansLoading = false;
      notifyListeners();
    }
  }

  WorkPlanModel? getWorkPlanById(String id) {
    final key = id.trim();
    try {
      return _workplans.firstWhere((wp) => (wp.id.trim() == key));
    } catch (e) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // 6. UTILITY METHODS
  // ---------------------------------------------------------------------------

  /// Helper to check if an id looks like a server UUID
  bool looksLikeUuid(String id) => _repository.looksLikeUuid(id);

  ActivityModel? getActivityById(String id) {
    try {
      return _activities.firstWhere((a) => a.id == id);
    } catch (e) {
      return null;
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  Future<void> refreshAll() async {
    await Future.wait([
      loadActivities(),
      loadActivityStats(),
      loadActivityRanking(period: _rankingPeriod),
      fetchUserLocation(), // using the new name
    ]);
  }

  // Legacy support
  Future<void> startActivity({
    required String title,
    required String rhk,
    required String description,
    String? workPlanId,
  }) async {
    await clockIn(
      title: title,
      workPlanId: workPlanId ?? '',
      description: description,
      notes: "RHK: $rhk",
    );
  }

  Future<void> finishActivity(String id, String imagePath) async {
    final file = File(imagePath);
    await clockOut(id);
    await uploadEvidence(id, file);
  }

  ActivityModel? getById(String id) {
    return getActivityById(id);
  }

  // --- VALIDATOR PER-ASSIGNEE CACHE ---
  final Map<String, List<ValidatorActivityModel>> _assigneeActivities = {};
  final Map<String, bool> _isAssigneeLoading = {};

  List<ValidatorActivityModel> getAssigneeActivities(String userId) => List.unmodifiable(_assigneeActivities[userId] ?? []);
  bool isAssigneeLoading(String userId) => _isAssigneeLoading[userId] ?? false;

  /// Fetch activities for a specific assignee (by userId). Falls back to empty list on error.
  /// Note: Does not call notifyListeners() to avoid setState during build errors.
  /// Caller should handle UI state updates.
  Future<List<ValidatorActivityModel>> getActivitiesForAssignee({required String userId, int? limit, int? offset}) async {
    _isAssigneeLoading[userId] = true;

    try {
      final activities = await _repository.getActivitiesByUser(userId, limit: limit, offset: offset);
      _assigneeActivities[userId] = activities;
      return activities;
    } catch (e) {
      print('Error fetching activities for assignee $userId: $e');
      _assigneeActivities[userId] = [];
      return [];
    } finally {
      _isAssigneeLoading[userId] = false;
    }
  }

  /// Ensure that a local placeholder activity has a server id. Returns the server activity if created/fetched.
  Future<ActivityModel?> ensureServerIdForActivity(String localActivityId) async {
    try {
      final created = await _repository.ensureActivityHasServerId(localActivityId);
      if (created == null) return null;

      // Replace or insert into internal lists
      final idx = _activities.indexWhere((a) => a.id == localActivityId);
      if (idx != -1) {
        _activities[idx] = created;
      } else {
        _activities.removeWhere((a) => a.id == localActivityId);
        _activities.insert(0, created);
      }

      // Also update validator cache if necessary
      notifyListeners();
      return created;
    } catch (e) {
      print('ensureServerIdForActivity error: $e');
      return null;
    }
  }

  int _computeTargetPeriod({
    required int? workdaysBulanan,
    required RankingPeriodType periodType,
  }) {
    final wd = (workdaysBulanan == null || workdaysBulanan <= 0) ? 20 : workdaysBulanan;
    switch (periodType) {
      case RankingPeriodType.weekly:
        final v = (wd / 4.0).round();
        return v < 1 ? 1 : v;
      case RankingPeriodType.monthly:
        return wd;
      case RankingPeriodType.yearly:
        return 12 * wd;
      case RankingPeriodType.custom:
        return wd;
    }
  }

  double _round1(double x) => (x * 10).roundToDouble() / 10.0;

  bool _isInRange(DateTime value, DateTime start, DateTime end) {
    return !value.isBefore(start) && !value.isAfter(end);
  }

  int _compareRanking(String aName, double aScore, String bName, double bScore) {
    final byScore = bScore.compareTo(aScore);
    if (byScore != 0) return byScore;
    return aName.toLowerCase().compareTo(bName.toLowerCase());
  }

  String _extractActivityUserName(ActivityModel a) {
    final dynamicAny = a as dynamic;
    final candidates = <String?>[
      dynamicAny.userName as String?,
      dynamicAny.employeeName as String?,
      dynamicAny.asnName as String?,
      dynamicAny.name as String?,
      dynamicAny.user?.name as String?,
    ];
    for (final c in candidates) {
      final v = (c ?? '').trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  String _extractActivityUserId(ActivityModel a) {
    final dynamicAny = a as dynamic;
    final candidates = <String?>[
      dynamicAny.userId as String?,
      dynamicAny.asnId as String?,
      dynamicAny.user?.id as String?,
      dynamicAny.employeeId as String?,
      dynamicAny.ownerId as String?,
    ];
    for (final c in candidates) {
      final v = (c ?? '').trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  List<RankingItem> _assignCompetitionRank(List<Map<String, dynamic>> rows) {
    final List<RankingItem> out = [];
    int prevRank = 0;
    double? prevScore;

    for (int i = 0; i < rows.length; i++) {
      final score = (rows[i]['score'] as num).toDouble();
      final rank = (prevScore != null && score == prevScore) ? prevRank : (i + 1);
      prevRank = rank;
      prevScore = score;

      out.add(RankingItem(
        userId: rows[i]['userId'] as String,
        name: rows[i]['name'] as String,
        completedCount: rows[i]['completedCount'] as int,
        score: score,
        rank: rank,
      ));
    }

    return out;
  }

  List<RankingItem> buildActivityRankingLocal({
    required DateTime start,
    required DateTime end,
  }) {
    final Map<String, Map<String, dynamic>> agg = {};

    for (final a in _activities) {
      if (a.status != ActivityStatus.done) continue;
      final t = a.endTime ?? a.startTime;
      if (!_isInRange(t, start, end)) continue;

      final userId = _extractActivityUserId(a);
      if (userId.isEmpty) continue;
      final name = _extractActivityUserName(a);

      agg.putIfAbsent(userId, () => {
            'name': name,
            'completedCount': 0,
          });
      agg[userId]!['completedCount'] = (agg[userId]!['completedCount'] as int) + 1;
    }

    final rows = agg.entries.map((e) {
      final completed = e.value['completedCount'] as int;
      return <String, dynamic>{
        'userId': e.key,
        'name': (e.value['name'] as String),
        'completedCount': completed,
        'score': completed.toDouble(),
      };
    }).toList();

    rows.sort((a, b) => _compareRanking(
          a['name'] as String,
          (a['score'] as num).toDouble(),
          b['name'] as String,
          (b['score'] as num).toDouble(),
        ));

    return _assignCompetitionRank(rows);
  }

  List<RankingItem> buildProductivityRankingLocal({
    required DateTime start,
    required DateTime end,
    required RankingPeriodType periodType,
    int? workdaysBulanan,
  }) {
    final target = _computeTargetPeriod(
      workdaysBulanan: workdaysBulanan,
      periodType: periodType,
    );

    final activityBase = buildActivityRankingLocal(start: start, end: end);

    final rows = activityBase.map((e) {
      final productivity = _round1((e.completedCount / target) * 100.0);
      return <String, dynamic>{
        'userId': e.userId,
        'name': e.name,
        'completedCount': e.completedCount,
        'score': productivity,
      };
    }).toList();

    rows.sort((a, b) => _compareRanking(
          a['name'] as String,
          (a['score'] as num).toDouble(),
          b['name'] as String,
          (b['score'] as num).toDouble(),
        ));

    return _assignCompetitionRank(rows);
  }
}
