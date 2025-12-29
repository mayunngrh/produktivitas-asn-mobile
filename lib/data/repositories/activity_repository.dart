import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../services/api_service.dart';
import '../services/local_db_service.dart';
import '../models/activity_model.dart';

class ActivityRepository {
  final ApiService _apiService;
  final LocalDatabaseService _localDb = LocalDatabaseService.instance;

  ActivityRepository(this._apiService);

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

        // Parse each item safely
        final activities = <ActivityModel>[];
        for (var item in data) {
          try {
            if (item is Map) {
              final map = item as Map<String, dynamic>;
              activities.add(ActivityModel.fromJson(map));
            }
          } catch (itemError) {
            print("DEBUG: Error parsing activity item: $itemError");
            print("DEBUG: Item: $item");
          }
        }

        print("DEBUG: Parsed activities count: ${activities.length}");

        // Cache them locally
        for (var a in activities) {
          await _localDb.saveActivity(a, isSynced: true);
        }
        return activities;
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
    if (await _hasInternet()) {
      try {
        final data = await _apiService.getActivity(id);
        print("DEBUG: Single activity response: $data");

        final activity = ActivityModel.fromJson(data);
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
      status: ActivityStatus.inProgress,
      location: location,
      notes: notes,
    );

    if (await _hasInternet()) {
      try {
        final serverData = await _apiService.clockIn(
          title: title,
          workPlanId: workPlanId,
          description: description,
          location: location,
          notes: notes,
        );
        final serverActivity = ActivityModel.fromJson(serverData);
        await _localDb.saveActivity(serverActivity, isSynced: true);
        return serverActivity;
      } catch (e) {
        print('Failed to clock in online, saving locally: $e');
        await _localDb.saveActivity(tempActivity, isSynced: false);
        return tempActivity;
      }
    } else {
      await _localDb.saveActivity(tempActivity, isSynced: false);
      return tempActivity;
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
        final serverData = await _apiService.clockOut(
          activityId,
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
    if (await _hasInternet()) {
      try {
        final serverData = await _apiService.uploadEvidence(activityId, file);
        final activity = ActivityModel.fromJson(serverData);
        await _localDb.saveActivity(activity, isSynced: true);
        return activity;
      } catch (e) {
        print('Failed to upload evidence online, saving locally: $e');
        return await _saveEvidenceLocally(activityId, file);
      }
    } else {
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
  // UPDATE ACTIVITY
  // ---------------------------------------------------------------------------
  Future<ActivityModel> updateActivity(
    String activityId,
    Map<String, dynamic> updates,
  ) async {
    if (await _hasInternet()) {
      try {
        final serverData = await _apiService.updateActivity(activityId, updates);
        final activity = ActivityModel.fromJson(serverData);
        await _localDb.saveActivity(activity, isSynced: true);
        return activity;
      } catch (e) {
        print('Failed to update activity online: $e');
        throw e;
      }
    } else {
      throw Exception('Cannot update activity while offline');
    }
  }

  // ---------------------------------------------------------------------------
  // VALIDATOR: List Pending Activities
  // ---------------------------------------------------------------------------
  Future<List<ActivityModel>> getValidatorPendingActivities({int? limit, int? offset}) async {
    if (await _hasInternet()) {
      try {
        final response = await _apiService.getValidatorPendingActivities(limit: limit, offset: offset);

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

        final activities = <ActivityModel>[];
        for (var item in data) {
          try {
            if (item is Map) activities.add(ActivityModel.fromJson(Map<String, dynamic>.from(item)));
          } catch (e) {
            print('DEBUG: Failed to parse validator activity item: $e');
          }
        }

        // Cache fetched pending items locally as synced
        for (var a in activities) {
          await _localDb.saveActivity(a, isSynced: true);
        }

        return activities;
      } catch (e) {
        print('Failed to fetch validator pending activities: $e');
        return [];
      }
    } else {
      // Offline: return locally stored activities that are likely pending (best-effort)
      final all = await _localDb.getAllActivities();
      return all.where((a) => a.status == ActivityStatus.pending).toList();
    }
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
      final data = await _apiService.rejectActivityValidator(activityId, reason: reason);
      final activity = ActivityModel.fromJson(data);
      await _localDb.saveActivity(activity, isSynced: true);
      return activity;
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
      final pending = all.where((a) => a.status == ActivityStatus.pending).length;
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
        // If activity has an evidence path, upload it
        if (activity.evidencePath != null) {
          final file = File(activity.evidencePath!);
          if (await file.exists()) {
            await uploadEvidence(activity.id, file);
          }
        } else {
          // Just sync the activity data
          await _apiService.updateActivity(activity.id, activity.toJson());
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
}

