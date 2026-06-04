import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../models/verification_status_model.dart';
import '../services/api_service.dart';
import '../services/local_db_service.dart';
import '../models/activity_model.dart';
import '../models/validator_activity_model.dart';

class ActivityRepository {
  final ApiService _apiService;
  final LocalDatabaseService _localDb = LocalDatabaseService.instance;

  ActivityRepository(this._apiService);

  // Resolve the identifier to use for server calls: use activity.id (server and local ids are unified)
  String _resolveServerId(ActivityModel activity) {
    // Prefer explicit serverId if present (this avoids sending local placeholder ids to the server)
    return (activity.serverId != null && activity.serverId!.isNotEmpty) ? activity.serverId! : activity.id;
  }

  /// Lightweight helper used by higher layers to determine whether an id
  /// probably refers to a server UUID. We avoid strict regex checks; use a
  /// simple heuristic (contains '-') which is sufficient for our needs and
  /// does not prevent local placeholder ids from being handled.
  bool looksLikeUuid(String id) {
    return id.contains('-');
  }

  // Check internet connectivity
  Future<bool> _hasInternet() async {
    final connectivityResult = await Connectivity().checkConnectivity();
    return connectivityResult != ConnectivityResult.none;
  }

  // ---------------------------------------------------------------------------
  // GET ALL ACTIVITIES
  // ---------------------------------------------------------------------------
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
    if (await _hasInternet()) {
      try {
        final response = await _apiService.getActivities(
          page: page,
          limit: limit,
          workPlanId: workPlanId,
          dateFrom: dateFrom,
          dateTo: dateTo,
          status: status,
          userId: userId,
          asnId: asnId,
        );

        print("DEBUG: Activity response type: ${response.runtimeType}");
        print("DEBUG: Activity response: $response");

        // Handle different response formats safely
        List<dynamic> data = [];

        try {
          // Response from getActivities is always a Map<String, dynamic>
          if (response.containsKey('data')) {
            final dataItem = response['data'];
            if (dataItem is List) {
              data = dataItem;
            } else if (dataItem is Map) {
              data = [dataItem];
            }
          }
          // If no 'data' key, keep data as empty list
        } catch (parseError) {
          print("DEBUG: Error parsing response format: $parseError");
          data = [];
        }

        print("DEBUG: Extracted activities data count: ${data.length}");
        print("DEBUG: Raw data items: $data");

        // Parse each item safely
        final activities = <ActivityModel>[];
        for (var i = 0; i < data.length; i++) {
          final item = data[i];
          try {
            if (item is Map) {
              print("DEBUG: Parsing activity $i: ${item['id']} - ${item['title']}");
              final map = Map<String, dynamic>.from(item);
              final activity = ActivityModel.fromJson(map);
              print("DEBUG: Successfully parsed activity: ${activity.id} - ${activity.title}");
              activities.add(activity);
            }
          } catch (itemError, stackTrace) {
            print("DEBUG: ❌ Error parsing activity item $i: $itemError");
            print("DEBUG: Stack trace: $stackTrace");
            print("DEBUG: Item data: $item");
          }
        }

        print("DEBUG: ✅ Successfully parsed ${activities.length} activities out of ${data.length} items");

        // Filter out activities with status == inProgress before caching/returning
        final filteredActivities = activities.where((a) => a.status != ActivityStatus.inProgress).toList();

        // Cache them locally
        for (var a in filteredActivities) {
          await _localDb.saveActivity(a, isSynced: true);
        }
        return filteredActivities;
      } catch (e, stackTrace) {
        print('Failed to fetch activities from server: $e');
        print('ERROR Stack: $stackTrace');
        return _localDb.getAllActivities();
      }
    } else {
      return _localDb.getAllActivities();
    }
  }

  // ---------------------------------------------------------------------------
  // GET SINGLE ACTIVITY
  // ---------------------------------------------------------------------------
  Future<ActivityModel?> getActivity(String id) async {
    // Try to find a local activity first. If it's a local placeholder
    // (no serverId) and we have internet, attempt to ensure it has a server
    // id before proceeding. This avoids calling GET /activity/:localId on
    // servers that expect UUIDs.
    final allLocal = await _localDb.getAllActivities();
    ActivityModel? local;
    try {
      // Match only by local id — we no longer maintain a separate serverId column in logic
      local = allLocal.firstWhere((a) => a.id == id);
    } catch (_) {
      local = null;
    }

    // If we found a local placeholder without a serverId, try to create/find server record
    // (local id isn't a UUID and we have internet, try to create/find server record
    if (local != null && !looksLikeUuid(local.id) && await _hasInternet()) {
      try {
        final ensured = await ensureActivityHasServerId(local.id);
        if (ensured != null) return ensured;
      } catch (e) {
        // ignore and fallback
      }
    }

    if (await _hasInternet()) {
      try {
        // If we have a local entry whose id looks like a UUID, prefer fetching by that id
        final fetchId = (local != null && looksLikeUuid(local.id)) ? local.id : id;
        final data = await _apiService.getActivity(fetchId);
        print('DEBUG getActivity: raw response runtimeType=${data.runtimeType}');
        try {
          if (data.containsKey('data')) {
            print('DEBUG getActivity: contained data key => ${data['data']}');
          }
        } catch (_) {}
        print("DEBUG: Single activity response: $data");

        ActivityModel activity = ActivityModel.fromJson(data);

        // FIX: Preserve local endTime if server doesn't provide it
        // This handles the case where activity is in verification and backend doesn't return clockOutTime
        if (activity.endTime == null && local != null && local.endTime != null) {
          print('DEBUG getActivity: ⚠️ Server returned null endTime, preserving local value: ${local.endTime}');
          activity = activity.copyWith(endTime: local.endTime);
        }

        // FIX: Preserve local rhk/workPlanId if server doesn't return them.
        // getActivitiesByUser() resolves rhk from the embedded workPlan object and
        // saves it to SQLite; a subsequent GET /activity/:id call must not wipe that out.
        if (activity.rhk.isEmpty && local != null && local.rhk.isNotEmpty) {
          print('DEBUG getActivity: ⚠️ Server returned empty rhk, preserving local value: "${local.rhk}"');
          activity = activity.copyWith(rhk: local.rhk);
        }
        if (activity.workPlanId == null && local != null && local.workPlanId != null) {
          print('DEBUG getActivity: ⚠️ Server returned null workPlanId, preserving local value: ${local.workPlanId}');
          activity = activity.copyWith(workPlanId: local.workPlanId);
        }

        // DEBUG: Log activity status and rejectionReason before enrichment check
        print('DEBUG getActivity: Parsed activity id=${activity.id}, status=${activity.status}, rejectionReason="${activity.rejectionReason}", endTime=${activity.endTime}"');

        // Enrich rejection reason from dedicated endpoint when detail payload does not include it.
        // Check for both rejected AND cancelled status
        final needsRejectionReason = (activity.status == ActivityStatus.rejected ||
                                       activity.status == ActivityStatus.cancelled);
        final hasNoReason = (activity.rejectionReason == null || activity.rejectionReason!.trim().isEmpty);
        print('DEBUG getActivity: needsRejectionReason=$needsRejectionReason (status=${activity.status}), hasNoReason=$hasNoReason');

        if (needsRejectionReason && hasNoReason) {
          print('DEBUG getActivity: 🔵 CALLING getActivityRejectionReason for id=$fetchId');
          try {
            final rejectionPayload = await _apiService.getActivityRejectionReason(fetchId);
            print('DEBUG getActivity: ✅ Got rejection payload: $rejectionPayload');
            final reason = _extractRejectionReason(rejectionPayload);
            print('DEBUG getActivity: Extracted reason: "$reason"');
            if (reason != null) {
              activity = activity.copyWith(rejectionReason: reason);
              print('DEBUG getActivity: ✅ Updated activity with rejection reason');
            } else {
              print('DEBUG getActivity: ⚠️ Extracted reason was null');
            }
          } catch (e, stackTrace) {
            print('DEBUG getActivity: ❌ Failed to fetch rejection reason for $fetchId: $e');
            print('DEBUG getActivity: Stack trace: $stackTrace');
          }
        } else {
          print('DEBUG getActivity: ⏭️ Skipping rejection reason fetch (needsRejectionReason=$needsRejectionReason, hasNoReason=$hasNoReason)');
        }

        await _localDb.saveActivity(activity, isSynced: true);
        return activity;
      } catch (e, stackTrace) {
        print('Failed to fetch activity from server: $e');
        print('Stack: $stackTrace');
      }

      // Fallback to local DB
      final localActivities = await _localDb.getAllActivities();
      try {
        return localActivities.firstWhere((a) => a.id == id);
      } catch (_) {
        return null;
      }
    } else {
      final localActivities = await _localDb.getAllActivities();
      try {
        return localActivities.firstWhere((a) => a.id == id);
      } catch (_) {
        return null;
      }
    }
  }

  // ---------------------------------------------------------------------------
  // CLOCK IN (Start Activity)
  // ---------------------------------------------------------------------------
  Future<ActivityModel> clockIn({
    required String title,
    required String workPlanId,
    String? description,
    String? location,
    String? notes,
  }) async {
    // Generate temporary local activity
    final tempActivity = ActivityModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      workPlanId: workPlanId,
      title: title,
      rhk: '-',
      description: description ?? '',
      startTime: DateTime.now(),
      createdAt: DateTime.now(),
      status: ActivityStatus.inProgress,
      location: location,
      notes: notes,
    );

    if (await _hasInternet()) {
      try {
        // Use the dedicated clock-in endpoint only. Do NOT fallback to
        // POST /activity (createActivity) because the server may have already
        // created the activity on clock-in, and calling createActivity would
        // produce a duplicate.
        final serverDataRaw = await _api_service_clockin_safe(
          title: title,
          workPlanId: workPlanId,
          description: description,
          location: location,
          notes: notes,
        );

        // Normalize possible wrappers like { "data": { ... } }
        Map<String, dynamic> serverData = Map<String, dynamic>.from(serverDataRaw);
        if (serverData.containsKey('data') && serverData['data'] is Map) {
          serverData = Map<String, dynamic>.from(serverData['data']);
        }

        print('DEBUG clockIn: serverData after normalization: $serverData');

        final serverActivity = ActivityModel.fromJson(serverData);
        await _localDb.saveActivity(serverActivity, isSynced: true);

        // Remove any local placeholder that represents the same activity to avoid duplicates
        await _removeLocalPlaceholdersMatching(serverActivity);

        return serverActivity;
      } catch (e) {
        print('clockIn failure: $e');
        rethrow;
      }
    } else {
      await _localDb.saveActivity(tempActivity, isSynced: false);
      return tempActivity;
    }
  }

  // Helper to call apiService.clockIn but avoid throwing raw exceptions so we can
  // implement a clean fallback strategy. Keeps logging compact.
  Future<Map<String, dynamic>> _api_service_clockin_safe({
    required String title,
    required String workPlanId,
    String? description,
    String? location,
    String? notes,
  }) async {
    try {
      final raw = await _apiService.clockIn(
        title: title,
        workPlanId: workPlanId,
        description: description,
        location: location,
        notes: notes,
      );

      // Normalize common wrappers like `{ "data": { ... } }`
      final map = Map<String, dynamic>.from(raw as Map);
      if (map.containsKey('data') && map['data'] is Map) {
        return Map<String, dynamic>.from(map['data']);
      }
      return map;
    } catch (e) {
      rethrow;
    }
  }

  // Remove local placeholder activities that likely correspond to the same server activity.
  Future<void> _removeLocalPlaceholdersMatching(ActivityModel serverActivity) async {
    try {
      final all = await _localDb.getAllActivities();
      for (var local in all) {
        // Consider it a placeholder if id doesn't look like UUID and it matches key fields.
        try {
          if (!looksLikeUuid(local.id) &&
              local.title == serverActivity.title &&
              (local.workPlanId ?? '') == (serverActivity.workPlanId ?? '') &&
              local.startTime.toIso8601String() == serverActivity.startTime.toIso8601String() &&
              local.id != serverActivity.id) {
            try {
              await _localDb.deleteActivity(local.id);
            } catch (_) {}
          }
        } catch (_) {}
      }
    } catch (e) {
      print('Warning: failed to remove local placeholders matching server activity: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // CLOCK OUT (End Activity)
  // ---------------------------------------------------------------------------
  Future<ActivityModel> clockOut(
    String activityId, {
    String? notes,
    String? location,
  }) async {
    if (await _hasInternet()) {
      try {
        // Try to find local activity and resolve server id
        final localActivities = await _localDb.getAllActivities();
        final local = localActivities.firstWhere((a) => a.id == activityId);
        final idForServer = _resolveServerId(local);

        final serverData = await _apiService.clockOut(
          idForServer,
          notes: notes,
          location: location,
        );
        final activity = ActivityModel.fromJson(serverData);
        await _localDb.saveActivity(activity, isSynced: true);
        return activity;
      } catch (e) {
        print('Failed to clock out online, saving locally: $e');
        return await _saveClockOutLocally(activityId, notes, location);
      }
    } else {
      return await _saveClockOutLocally(activityId, notes, location);
    }
  }

  Future<ActivityModel> _saveClockOutLocally(
    String activityId,
    String? notes,
    String? location,
  ) async {
    final allActivities = await _localDb.getAllActivities();
    ActivityModel? existing;

    try {
      existing = allActivities.firstWhere((a) => a.id == activityId);
    } catch (e) {
      throw Exception('Activity not found');
    }

    final updated = existing.copyWith(
      endTime: DateTime.now(),
      status: ActivityStatus.done,
      notes: notes ?? existing.notes,
      location: location ?? existing.location,
      duration: DateTime.now().difference(existing.startTime).inSeconds,
    );

    await _localDb.saveActivity(updated, isSynced: false);
    return updated;
  }

  // ---------------------------------------------------------------------------
  // UPLOAD EVIDENCE
  // ---------------------------------------------------------------------------
  Future<ActivityModel> uploadEvidence(String activityId, File file) async {
    print('🔵 DEBUG repo.uploadEvidence: Starting upload');
    print('   Activity ID: $activityId');
    print('   File path: ${file.path}');

    if (await _hasInternet()) {
      try {
        print('🔵 DEBUG repo.uploadEvidence: Online - attempting server upload');

        final allActivities = await _localDb.getAllActivities();
        final local = allActivities.firstWhere((a) => a.id == activityId);
        final idForServer = _resolveServerId(local);

        print('🔵 DEBUG repo.uploadEvidence: Uploading file=${file.path}');
        print('   Local activity id=${local.id}, serverId=${local.serverId}, idForServer=$idForServer');

        final serverData = await _apiService.uploadEvidence(idForServer, file);

        print('DEBUG repo.uploadEvidence: Received serverData type=${serverData.runtimeType}');
        print('DEBUG repo.uploadEvidence: serverData=$serverData');

        // Some backends return only a file URL or a minimal object. Try to normalize.
        Map<String, dynamic> normalized = Map<String, dynamic>.from(serverData);
        String? evidenceUrl;
        String? tryPick(Map<String, dynamic> m) {
          for (final k in const ['evidenceUrl', 'evidence_url', 'secure_url', 'secureUrl', 'url']) {
            final v = m[k];
            print('DEBUG repo.uploadEvidence: Checking key=$k, value=$v');
            if (v is String && v.trim().isNotEmpty) return v;
          }
          return null;
        }
        evidenceUrl = tryPick(normalized);
        print('DEBUG repo.uploadEvidence: Found evidenceUrl=$evidenceUrl from top-level keys');

        if (evidenceUrl == null) {
          print('DEBUG repo.uploadEvidence: Trying nested extraction...');
          final data = normalized['data'];
          if (data is Map) {
            evidenceUrl = tryPick(Map<String, dynamic>.from(data));
            print('DEBUG repo.uploadEvidence: Found in data wrapper: $evidenceUrl');
          }
          final fileObj = normalized['file'];
          if (evidenceUrl == null && fileObj is Map) {
            evidenceUrl = tryPick(Map<String, dynamic>.from(fileObj));
            print('DEBUG repo.uploadEvidence: Found in file wrapper: $evidenceUrl');
          }
        }

        print('DEBUG repo.uploadEvidence: Final evidenceUrl=$evidenceUrl');

        ActivityModel activity;
        try {
          // If the payload looks like a full activity, parse it directly
          if (normalized.containsKey('id') || normalized.containsKey('uuid') || normalized.containsKey('server_id') || normalized.containsKey('status')) {
            print('DEBUG repo.uploadEvidence: Parsing full activity from response');
            activity = ActivityModel.fromJson(normalized);
          } else {
            // Fallback: update local record with evidenceUrl only
            print('DEBUG repo.uploadEvidence: Response is minimal; copying local activity and setting evidenceUrl');
            activity = local.copyWith(evidenceUrl: evidenceUrl ?? local.evidenceUrl);
          }
        } catch (e) {
          // Parsing failed — still update evidenceUrl if we could extract it
          print('DEBUG repo.uploadEvidence: Parse failed: $e, copying with evidenceUrl=$evidenceUrl');
          activity = local.copyWith(evidenceUrl: evidenceUrl ?? local.evidenceUrl);
        }

        if (activity.evidenceUrl == null && evidenceUrl != null) {
          print('DEBUG repo.uploadEvidence: Activity still has null evidenceUrl, forcing merge');
          activity = activity.copyWith(evidenceUrl: evidenceUrl);
        }

        print('🔵 DEBUG repo.uploadEvidence: Final activity.evidenceUrl=${activity.evidenceUrl}');
        await _localDb.saveActivity(activity, isSynced: true);
        print('✅ DEBUG repo.uploadEvidence: Activity saved successfully');
        return activity;
      } catch (e, stackTrace) {
        print('❌ DEBUG repo.uploadEvidence: Upload failed online: $e');
        print('   Stack trace: $stackTrace');
        print('Failed to upload evidence online, saving locally: $e');
        return await _saveEvidenceLocally(activityId, file);
      }
    } else {
      print('⚠️ DEBUG repo.uploadEvidence: Offline, saving locally only');
      return await _saveEvidenceLocally(activityId, file);
    }
  }

  Future<ActivityModel> _saveEvidenceLocally(String activityId, File file) async {
    final allActivities = await _localDb.getAllActivities();
    ActivityModel? existing;

    try {
      existing = allActivities.firstWhere((a) => a.id == activityId);
    } catch (e) {
      throw Exception('Activity not found');
    }

    final updated = existing.copyWith(
      evidencePath: file.path,
    );

    await _localDb.saveActivity(updated, isSynced: false);
    return updated;
  }

  // ---------------------------------------------------------------------------
  // GET ACTIVITY STATS
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> getActivityStats() async {
    if (await _hasInternet()) {
      try {
        final stats = await _apiService.getActivityStats();
        print("DEBUG: Stats response: $stats");
        return stats;
      } catch (e) {
        print('Failed to fetch stats from server: $e');
        print('Stats error stack: ${e.toString()}');
        return _calculateLocalStats();
      }
    } else {
      return _calculateLocalStats();
    }
  }

  Future<Map<String, dynamic>> _calculateLocalStats() async {
    final activities = await _localDb.getAllActivities();
    final now = DateTime.now();
    final todayActivities = activities.where((a) {
      return a.startTime.year == now.year &&
          a.startTime.month == now.month &&
          a.startTime.day == now.day;
    }).toList();

    return {
      'total': activities.length,
      'today': todayActivities.length,
      'inProgress': activities.where((a) => a.status == ActivityStatus.inProgress).length,
      'completed': activities.where((a) => a.status == ActivityStatus.done).length,
    };
  }

  // ---------------------------------------------------------------------------
  // GET ACTIVITY RANKING
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> getActivityRanking({String period = 'monthly'}) async {
    if (await _hasInternet()) {
      try {
        final ranking = await _apiService.getActivityRanking(period: period);
        print("═══════════════════════════════════════");
        print("🔵 RANKING API RESPONSE DEBUG");
        print("   Period: $period");
        print("   Raw response type: ${ranking.runtimeType}");
        print("   Raw response: $ranking");
        if (ranking is Map) {
          print("   Keys: ${ranking.keys.toList()}");
          if (ranking.containsKey('currentUser')) {
            print("   currentUser: ${ranking['currentUser']}");
          }
          if (ranking.containsKey('data')) {
            print("   data: ${ranking['data']}");
          }
        }
        print("═══════════════════════════════════════");
        return ranking;
      } catch (e, stackTrace) {
        print('Failed to fetch ranking from server: $e');
        print('Stack trace: $stackTrace');
        return {};
      }
    } else {
      print("⚠️ No internet connection, returning empty ranking");
      return {};
    }
  }

  // ---------------------------------------------------------------------------
  // GET DASHBOARD RANKINGS (New endpoint)
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> getDashboardRankings({
    required String metric,
    required String startDate, // Required by API
    String? endDate,
    String? instansiId,
    String? role,
    int limit = 10,
    int offset = 0,
  }) async {
    if (await _hasInternet()) {
      try {
        print("═══════════════════════════════════════");
        print("🔵 DASHBOARD RANKINGS API REQUEST");
        print("   metric: $metric");
        print("   startDate: $startDate");
        print("   endDate: $endDate");
        print("   instansiId: $instansiId");
        print("   role: $role");
        print("   limit: $limit, offset: $offset");
        print("═══════════════════════════════════════");

        final ranking = await _apiService.getDashboardRankings(
          metric: metric,
          startDate: startDate,
          endDate: endDate,
          instansiId: instansiId,
          role: role,
          limit: limit,
          offset: offset,
        );

        print("═══════════════════════════════════════");
        print("🔵 DASHBOARD RANKINGS API RESPONSE");
        print("   Raw response type: ${ranking.runtimeType}");
        print("   Raw response: $ranking");
        if (ranking is Map) {
          print("   Keys: ${ranking.keys.toList()}");
          if (ranking.containsKey('data')) {
            final dataList = ranking['data'];
            print("   data items count: ${dataList is List ? dataList.length : 'N/A'}");
            if (dataList is List && dataList.isNotEmpty) {
              print("   First item: ${dataList[0]}");
            }
          }
        }
        print("═══════════════════════════════════════");

        return ranking;
      } catch (e, stackTrace) {
        print('Failed to fetch dashboard rankings from server: $e');
        print('Stack trace: $stackTrace');
        return {};
      }
    } else {
      print("⚠️ No internet connection, returning empty dashboard rankings");
      return {};
    }
  }

  // ---------------------------------------------------------------------------
  // GET CURRENT USER RANKINGS (New endpoint - returns both rankings in one call)
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> getCurrentUserRankings({
    required String period,
  }) async {
    if (await _hasInternet()) {
      try {
        print("═══════════════════════════════════════");
        print("🔵 CURRENT USER RANKINGS API REQUEST");
        print("   period: $period");
        print("═══════════════════════════════════════");

        final ranking = await _apiService.getCurrentUserRankings(
          period: period,
        );

        print("═══════════════════════════════════════");
        print("🔵 CURRENT USER RANKINGS API RESPONSE");
        print("   Raw response: $ranking");
        print("═══════════════════════════════════════");

        return ranking;
      } catch (e, stackTrace) {
        print('Failed to fetch current user rankings from server: $e');
        print('Stack trace: $stackTrace');
        return {};
      }
    } else {
      print("⚠️ No internet connection, returning empty current user rankings");
      return {};
    }
  }

  // ---------------------------------------------------------------------------
  // UPDATE ACTIVITY
  // ---------------------------------------------------------------------------
  Future<ActivityModel> updateActivity(
    String activityId,
    Map<String, dynamic> updates,
  ) async {
    // If offline, just update local copy and mark unsynced
    if (!await _hasInternet()) {
      // Try to find existing local activity
      final local = await getActivity(activityId);
      if (local == null) throw Exception('Activity not found locally');

      final updatedLocal = local.copyWith(
        title: updates['title'] ?? local.title,
        rhk: updates['rhk'] ?? local.rhk,
        description: updates['description'] ?? local.description,
        activityType: local.activityType,
        endTime: updates['endTime'] ?? local.endTime,
        evidencePath: updates['evidence_path'] ?? updates['evidencePath'] ?? local.evidencePath,
        evidenceUrl: updates['evidenceUrl'] ?? local.evidenceUrl,
        status: local.status,
        location: updates['location'] ?? local.location,
        notes: updates['notes'] ?? local.notes,
        duration: updates['duration'] ?? local.duration,
      );

      await _localDb.saveActivity(updatedLocal, isSynced: false);
      return updatedLocal;
    }

    // Online: if the id is not a server UUID, create the activity on server instead
    // Note: activityId may be local placeholder; find local activity and use its serverId if present
    ActivityModel? localActivity;
    try {
      localActivity = await getActivity(activityId);
    } catch (_) {
      localActivity = null;
    }

    // Determine which identifier to use for server calls. Prefer explicit serverId when present.
    String idToUse = activityId;
    if (localActivity != null) {
      idToUse = _resolveServerId(localActivity);
    }

    // Debug: log id resolution for diagnosis
    try {
      print('DEBUG updateActivity: activityId=$activityId, localActivity.serverId=${localActivity?.serverId}, idToUse=$idToUse, idFromServer=${idToUse == localActivity?.serverId}');
    } catch (_) {}

    // If idToUse does not look like a UUID then we don't have a server identifier yet.
    // Try to ensure the local placeholder is mapped to a server record (avoid duplicates).
    if (!looksLikeUuid(idToUse) && localActivity != null) {
      try {
        final ensured = await ensureActivityHasServerId(localActivity.id);
        if (ensured != null) {
          // We now have a server-backed activity; use its id for the update
          idToUse = _resolveServerId(ensured);
        }
      } catch (e) {
        // ignore and fallback to original create path
      }

      // If after ensuring we still don't have a server-like id, create via createActivity
      if (!looksLikeUuid(idToUse)) {
        try {
          // Get local activity to fill missing fields
          final local = localActivity;

          final workPlanId = updates['workPlanId'] ?? local.workPlanId ?? '';
          final description = updates['description'] ?? updates['title'] ?? local.description ?? local.title;
          final activityTypeRaw = updates['activityType'] ?? (local.activityType != null ? local.activityType.toString().split('.').last : null);
          final activityTypeMapped = _mapActivityTypeToServer(activityTypeRaw);
          final status = updates['status'] ?? null;
          final notes = updates['notes'] ?? local.notes;
          final location = updates['location'] ?? local.location;
          final startDate = local.startTime.toIso8601String();
          final endDate = (updates['endTime'] != null) ? updates['endTime'].toString() : local.endTime?.toIso8601String();

          final serverData = await _apiService.createActivity(
            title: _ensureValidTitle(local.title),
            workPlanId: workPlanId,
            description: description,
            activityType: activityTypeMapped,
            status: status,
            notes: notes,
            location: location,
            startDate: startDate,
            endDate: endDate,
          );

          final created = ActivityModel.fromJson(serverData);
          // Save server activity and remove old local placeholder
          await _localDb.saveActivity(created, isSynced: true);
          try {
            await _localDb.deleteActivity(activityId);
          } catch (_) {}
          return created;
        } catch (e) {
          print('Failed to create activity while updating local placeholder: $e');
          rethrow;
        }
      }
    }

    // Normal online update with server UUID
    try {
      final serverData = await _apiService.updateActivity(idToUse, updates);
      final activity = ActivityModel.fromJson(serverData);
      await _localDb.saveActivity(activity, isSynced: true);
      return activity;
    } catch (e) {
      print('Failed to update activity online: $e');
      throw e;
    }
  }

  // ---------------------------------------------------------------------------
  // DELETE ACTIVITY
  // ---------------------------------------------------------------------------
  /// Delete activity. Returns true if deletion succeeded (server delete when online,
  /// or local deletion when offline). Returns false when server delete failed.
  Future<bool> deleteActivity(String activityId) async {
     try {
       final allLocal = await _localDb.getAllActivities();
       ActivityModel? local;
       try {
         local = allLocal.firstWhere((a) => a.id == activityId);
       } catch (_) {
         local = null;
       }

       // If online, attempt server delete and require success.
       if (await _hasInternet()) {
         // If local exists but doesn't have a server id, try to ensure a server record first
         String idToDelete;
         if (local != null && (local.serverId == null || local.serverId!.isEmpty)) {
           try {
             final ensured = await ensureActivityHasServerId(local.id);
             if (ensured != null) {
               idToDelete = _resolveServerId(ensured);
             } else {
               // Could not ensure server record — safe fallback: delete local only
               await _localDb.deleteActivity(local.id);
               return true;
             }
           } catch (e) {
             print('ERROR repo.deleteActivity: ensureActivityHasServerId failed: $e');
             // Fallback: delete local only
             try {
               await _localDb.deleteActivity(local.id);
               return true;
             } catch (e2) {
               print('ERROR repo.deleteActivity: failed to delete local after ensure failure: $e2');
               return false;
             }
           }
         } else {
           idToDelete = (local != null) ? _resolveServerId(local) : activityId;
         }

         try {
           print('DEBUG repo.deleteActivity: attempting server DELETE /activity/$idToDelete');
           await _apiService.deleteActivity(idToDelete);
           print('DEBUG repo.deleteActivity: server DELETE succeeded for id=$idToDelete');
         } catch (e) {
           print('ERROR repo.deleteActivity: server DELETE failed for id=$idToDelete: $e');
           // Don't remove local record so user can retry; surface failure to caller
           return false;
         }

         // Server delete succeeded — remove local record if exists
         try {
           if (local != null) {
             await _localDb.deleteActivity(local.id);
           } else {
             await _localDb.deleteActivity(activityId);
           }
         } catch (e) {
           print('Warning: failed to delete local activity record after server delete: $e');
         }

         return true;
       }

      // Offline: remove only local record
      try {
        if (local != null) {
          await _localDb.deleteActivity(local.id);
        } else {
          await _localDb.deleteActivity(activityId);
        }
        return true;
      } catch (e) {
        print('Error deleting local activity while offline: $e');
        return false;
      }
    } catch (e) {
      print('Unexpected error in deleteActivity: $e');
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // VALIDATOR: List Pending Activities
  // ---------------------------------------------------------------------------
  Future<List<VerificationStatusModel>> getValidatorAssignees({int? limit, int? offset}) async {
    if (await _hasInternet()) {
      try {
        final response = await _apiService.getValidatorAssignees(limit: limit, offset: offset);

        final verification = <VerificationStatusModel>[];
        for (var item in response) {
          try {
            verification.add(VerificationStatusModel.fromJson(Map<String, dynamic>.from(item)));
                    } catch (e) {
            print('DEBUG: Failed to parse validator item: $e');
          }
        }

        return verification;
      } catch (e) {
        print('Failed to fetch validator assignees: $e');
        return [];
      }
    } else {
      return [];
    }
  }

  Future<List<ValidatorActivityModel>> getValidatorActivities({int? limit, int? offset, String? status, String? userId, String? asnId}) async {
    if (await _hasInternet()) {
      try {
        final response = await _apiService.getValidatorActivities(limit: limit, offset: offset, status: status, userId: userId, asnId: asnId);

        // Response expected to be a Map with optional 'data' key.
        List<dynamic> data = [];
        if (response.containsKey('data')) {
          final d = response['data'];
          if (d is List) {
            data = d;
          } else if (d is Map) {
            data = [d];
          }
        }

        final activities = <ValidatorActivityModel>[];
        for (var item in data) {
          try {
            if (item is Map) activities.add(ValidatorActivityModel.fromJson(Map<String, dynamic>.from(item)));
          } catch (e) {
            print('DEBUG: Failed to parse validator activity item: $e');
          }
        }

        // Filter out in-progress activities
        final filtered = activities.where((a) => a.status != ActivityStatus.inProgress).toList();

        // Cache fetched items locally as synced
        for (var a in filtered) {
          await _localDb.saveActivity(a, isSynced: true);
        }

        return filtered;
      } catch (e) {
        print('Failed to fetch validator activities: $e');
        return [];
      }
    } else {
      return [];
    }
  }

  Future<List<ValidatorActivityModel>> getValidatorPendingActivities({int? limit, int? offset}) async {
    return getValidatorActivities(limit: limit, offset: offset, status: 'IN_VERIFICATION');
  }

  // ---------------------------------------------------------------------------
  // VALIDATOR: Approve Activity
  // ---------------------------------------------------------------------------
  Future<ActivityModel> approveActivityAsValidator(String activityId, {String? reason}) async {
    if (await _hasInternet()) {
      final data = await _apiService.approveActivityValidator(activityId, reason: reason);
      final activity = ActivityModel.fromJson(data);
      await _localDb.saveActivity(activity, isSynced: true);
      return activity;
    } else {
      throw Exception('Tidak dapat menyetujui aktivitas saat offline');
    }
  }

  // ---------------------------------------------------------------------------
  // VALIDATOR: Reject Activity
  // ---------------------------------------------------------------------------
  Future<ActivityModel> rejectActivityAsValidator(String activityId, {required String reason}) async {
    if (await _hasInternet()) {
      try {
        // Debug: log that repository received the reject request and the reason
        try {
          print('DEBUG repo.rejectActivityAsValidator: activityId=$activityId reason="${reason}"');
        } catch (_) {}
        final data = await _apiService.rejectActivityValidator(activityId, reason: reason);
        try {
          print('DEBUG repo.rejectActivityAsValidator: server response => $data');
        } catch (_) {}
        final activity = ActivityModel.fromJson(data);
        await _localDb.saveActivity(activity, isSynced: true);
        return activity;
      } catch (e) {
        print('Failed to reject activity online: $e');
        throw e;
      }
    } else {
      throw Exception('Tidak dapat menolak aktivitas saat offline');
    }
  }

  // ---------------------------------------------------------------------------
  // VALIDATOR: Dashboard
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> getValidatorDashboard() async {
    if (await _hasInternet()) {
      try {
        return await _apiService.getValidatorDashboard();
      } catch (e) {
        print('Failed to fetch validator dashboard: $e');
        return {'total': 0, 'approved': 0, 'rejected': 0, 'pending': 0, 'approvalRate': 0.0};
      }
    } else {
      // Compute local best-effort dashboard
      final all = await _localDb.getAllActivities();
      final total = all.length;
      final approved = all.where((a) => false).length; // No explicit verification status locally
      final rejected = all.where((a) => false).length;
      final pending = all.where((a) => a.status == ActivityStatus.rejected).length;
      final approvalRate = (approved + rejected) == 0 ? 0.0 : (approved / (approved + rejected));

      return {
        'total': total,
        'approved': approved,
        'rejected': rejected,
        'pending': pending,
        'approvalRate': approvalRate,
      };
    }
  }

  // ---------------------------------------------------------------------------
  // SYNC UNSYNCED ACTIVITIES
  // ---------------------------------------------------------------------------
  Future<void> syncUnsyncedActivities() async {
    if (!await _hasInternet()) return;

    final unsyncedActivities = await _localDb.getUnsyncedActivities();

    for (var activity in unsyncedActivities) {
      try {
        // If activity has no serverId, create it on server first
        ActivityModel current = activity;
        if (activity.serverId == null || activity.serverId!.isEmpty) {
          try {
            final serverData = await _apiService.createActivity(
              title: _ensureValidTitle(activity.title),
              workPlanId: activity.workPlanId ?? '',
              description: activity.description,
              activityType: _mapActivityTypeToServer(activity.activityType),
              status: activity.status.toString().split('.').last,
              notes: activity.notes,
              location: activity.location,
              startDate: activity.startTime.toIso8601String(),
              endDate: activity.endTime?.toIso8601String(),
            );

            final created = ActivityModel.fromJson(serverData);
            await _localDb.saveActivity(created, isSynced: true);
            // delete old placeholder
            await _localDb.deleteActivity(activity.id);
            current = created;
          } catch (e) {
            print('Failed to create remote for local activity ${activity.id}: $e');
            // continue to next activity
            continue;
          }
        }

        // Now current has a server id
        if (current.evidencePath != null) {
          final file = File(current.evidencePath!);
          if (await file.exists()) {
            await uploadEvidence(current.id, file);
          }
        } else {
          // Just sync the activity data
          // Ensure we call update with server identifier (resolve server id if needed)
          final idToUpdate = _resolveServerId(current);
          await _apiService.updateActivity(idToUpdate, current.toJson());
        }
      } catch (e) {
        print('Failed to sync activity ${activity.id}: $e');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // GET WORKPLANS
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> getWorkPlans({int? page, int? limit, String? userId}) async {
    if (await _hasInternet()) {
      try {
        return await _apiService.getWorkPlans(page: page, limit: limit, userId: userId);
      } catch (e) {
        print('Failed to fetch workplans from server: $e');
        return [];
      }
    }
    return [];
  }

  // ---------------------------------------------------------------------------
  // GET ACTIVITIES BY USER
  // ---------------------------------------------------------------------------
  Future<List<ValidatorActivityModel>> getActivitiesByUser(String userId, {int? limit, int? offset}) async {
    if (await _hasInternet()) {
      try {
        final response = await _apiService.getActivitiesByUser(userId, page: offset, limit: limit);

        List<dynamic> data = [];
        if (response.containsKey('data')) {
          final d = response['data'];
          if (d is List) {
            data = d;
          } else if (d is Map) {
            data = [d];
          }
        }

        final activities = <ValidatorActivityModel>[];
        for (var item in data) {
          try {
            if (item is Map) activities.add(ValidatorActivityModel.fromJson(Map<String, dynamic>.from(item)));
          } catch (e) {
            print('DEBUG: Failed to parse activity for user $userId: $e');
          }
        }

        // Filter out in-progress activities
        final filtered = activities.where((a) => a.status != ActivityStatus.inProgress).toList();

        for (var a in filtered) {
          await _localDb.saveActivity(a, isSynced: true);
        }

        return filtered;
      } catch (e) {
        print('Failed to fetch activities by user $userId: $e');
        return [];
      }
    } else {
      // Fallback: return empty list when offline (local mapping not implemented)
      return [];
    }
  }

  // ---------------------------------------------------------------------------
  // GET ALL ACTIVITIES (RAW - include inProgress)
  // ---------------------------------------------------------------------------
  /// Fetch all activities from server (if online) or from local DB (if offline).
  /// Unlike `getActivities`, this method does NOT filter out activities with
  /// status == inProgress. Useful when the UI needs the complete list.
  Future<List<ActivityModel>> getAllActivitiesRaw({
    int? page,
    int? limit,
    String? workPlanId,
    String? dateFrom,
    String? dateTo,
    String? status,
    String? userId,
    String? asnId,
  }) async {
    if (await _hasInternet()) {
      try {
        // *** PERFORMANCE MONITORING ***
        final sw = Stopwatch()..start();

        final response = await _apiService.getActivities(
          page: page,
          limit: limit,
          workPlanId: workPlanId,
          dateFrom: dateFrom,
          dateTo: dateTo,
          status: status,
          userId: userId,
          asnId: asnId,
        );

        final apiDuration = sw.elapsedMilliseconds;
        print('⏱️ API CALL /activities (limit=$limit): ${apiDuration}ms');

        // Handle different response formats safely
        List<dynamic> data = [];
        try {
          if (response.containsKey('data')) {
            final dataItem = response['data'];
            if (dataItem is List) {
              data = dataItem;
            } else if (dataItem is Map) {
              data = [dataItem];
            }
          }
        } catch (parseError) {
          print("DEBUG getAllActivitiesRaw: Error parsing response format: $parseError");
          data = [];
        }

        final parseStartTime = sw.elapsedMilliseconds;
        final activities = <ActivityModel>[];
        for (var i = 0; i < data.length; i++) {
          final item = data[i];
          try {
            if (item is Map) {
              final map = Map<String, dynamic>.from(item);
              final activity = ActivityModel.fromJson(map);
              activities.add(activity);
            }
          } catch (itemError, stackTrace) {
            print("DEBUG getAllActivitiesRaw: ❌ Error parsing activity item $i: $itemError");
            print("DEBUG: Stack trace: $stackTrace");
            print("DEBUG: Item data: $item");
          }
        }

        final parseDuration = sw.elapsedMilliseconds - parseStartTime;
        print('⏱️ JSON PARSING (${activities.length} items): ${parseDuration}ms');

        // Cache all fetched items locally as synced
        for (var a in activities) {
          await _localDb.saveActivity(a, isSynced: true);
        }

        print('✅ getAllActivitiesRaw completed: API=${apiDuration}ms, Parse=${parseDuration}ms, Total=${sw.elapsedMilliseconds}ms');

        return activities;
      } catch (e, stackTrace) {
        print('getAllActivitiesRaw: Failed to fetch activities from server: $e');
        print('ERROR Stack: $stackTrace');
        return _localDb.getAllActivities();
      }
    } else {
      return _localDb.getAllActivities();
    }
  }

  /// Ensure an activity with a local placeholder id is created on the server and replaced locally.
  /// If the given id already looks like a UUID, it simply fetches and returns the server activity.
  Future<ActivityModel?> ensureActivityHasServerId(String activityId) async {
    // Try to find a local activity by id or serverId
    final all = await _localDb.getAllActivities();
    ActivityModel? local;
    try {
      local = all.firstWhere((a) => a.id == activityId);
    } catch (_) {
      local = null;
    }

    // If no local and the provided id might be a server id, try to fetch it
    if (local == null && await _hasInternet()) {
      try {
        final serverActivity = await getActivity(activityId);
        return serverActivity;
      } catch (_) {}
    }

    if (local == null) return null;

    // If local has an id that looks like a server UUID, try to fetch the server-backed record
    if (looksLikeUuid(local.id)) {
      try {
        final serverActivity = await getActivity(local.id);
        return serverActivity;
      } catch (_) {}
    }

    // If offline we cannot create server record now
    if (!await _hasInternet()) return null;

    final localNonNull = local;

    try {
      // FIRST: try to find if the local DB already contains a server-backed record
      // that represents the same activity (same title + start_time + workPlanId).
      try {
        final candidate = all.firstWhere((a) {
          // Candidate matches by same title/workplan/start. Use its id regardless of serverId column.
          final sameTitle = (a.title == localNonNull.title);
          final sameWorkplan = (a.workPlanId == localNonNull.workPlanId);
          final sameStart = (a.startTime.toIso8601String() == localNonNull.startTime.toIso8601String());
          return sameTitle && sameWorkplan && sameStart && looksLikeUuid(a.id);
        });
        // Found an existing server-backed activity locally; return it
        return candidate;
      } catch (_) {
        // No candidate found — continue to create on server
      }

      final serverData = await _apiService.createActivity(
        title: _ensureValidTitle(localNonNull.title),
        workPlanId: localNonNull.workPlanId ?? '',
        description: localNonNull.description,
        activityType: _mapActivityTypeToServer(localNonNull.activityType),
        status: localNonNull.status.toString().split('.').last,
        notes: localNonNull.notes,
        location: localNonNull.location,
        startDate: localNonNull.startTime.toIso8601String(),
        endDate: localNonNull.endTime?.toIso8601String(),
      );

      final created = ActivityModel.fromJson(serverData);
      await _localDb.saveActivity(created, isSynced: true);
      await _localDb.deleteActivity(activityId);
      return created;
    } catch (e) {
      print('ensureActivityHasServerId: failed to create server activity for local $activityId: $e');
      return null;
    }
  }

  // Helper: ensure title is a non-empty readable string. Accepts any input safely.
  String _ensureValidTitle(dynamic maybeTitle) {
    if (maybeTitle == null) return 'Untitled activity';
    if (maybeTitle is String) {
      final t = maybeTitle.trim();
      if (t.isEmpty) return 'Untitled activity';
      if (t.length < 3) return t.padRight(3, 'x');
      return t;
    }
    try {
      final s = maybeTitle.toString();
      final t = s.trim();
      if (t.isEmpty) return 'Untitled activity';
      if (t.length < 3) return t.padRight(3, 'x');
      return t;
    } catch (_) {
      return 'Untitled activity';
    }
  }

  // Map various local activity-type values (enums, strings) to server-expected values.
  // The server commonly expects 'CLOCK_IN' or 'CLOCK_OUT' for clock activities; fall back to 'CLOCK_IN'.
  String? _mapActivityTypeToServer(dynamic activityTypeOrStatus) {
    if (activityTypeOrStatus == null) return null;
    final s = activityTypeOrStatus.toString().toLowerCase();
    if (s.contains('clock') && s.contains('out')) return 'CLOCK_OUT';
    if (s.contains('clock') && s.contains('in')) return 'CLOCK_IN';
    if (s.contains('out')) return 'CLOCK_OUT';
    if (s.contains('in')) return 'CLOCK_IN';
    // If it's a known activity type (fieldWork, officeWork, meeting, other) default to CLOCK_IN
    if (s.contains('field') || s.contains('office') || s.contains('meeting') || s.contains('other')) return 'CLOCK_IN';
    // Default fallback
    return 'CLOCK_IN';
  }

  String? _extractRejectionReason(Map<String, dynamic> payload) {
    final reason = payload['reason'] ?? payload['rejection_reason'] ?? payload['rejected_reason'] ?? payload['rejectionReason'];
    if (reason is String && reason.trim().isNotEmpty) {
      return reason.trim();
    }
    return null;
  }
}
