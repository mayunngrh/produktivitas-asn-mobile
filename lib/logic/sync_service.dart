import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import '../data/models/activity_model.dart';
import '../data/services/local_db_service.dart';
import '../data/services/api_service.dart';

class SyncService {
  final ApiService _apiService;
  final LocalDatabaseService _localDb = LocalDatabaseService.instance;

  SyncService(this._apiService) {
    // Listen to network changes
    Connectivity().onConnectivityChanged.listen((result) {
      if (result != ConnectivityResult.none) {
        _processSyncQueue();
      }
    });
  }

  Future<void> _processSyncQueue() async {
    print("Internet Restored. Checking for unsynced data...");

    final List<ActivityModel> pendingActivities = await _localDb.getUnsyncedActivities();

    for (ActivityModel activity in pendingActivities) {
      try {
        if (activity.status == ActivityStatus.done && activity.evidencePath != null) {
          await _syncFinishedActivity(activity);
        } else {
          await _syncStartActivity(activity);
        }
      } catch (e) {
        print("Failed to sync item ${activity.id}: $e");
      }
    }
  }

  Future<void> _syncStartActivity(ActivityModel activity) async {
    await _apiService.startActivity(activity.toJson());
    await _localDb.saveActivity(activity, isSynced: true);
  }

  Future<void> _syncFinishedActivity(ActivityModel activity) async {
    String fileName = activity.evidencePath!.split('/').last;

    FormData formData = FormData.fromMap({
      'status': 'done',
      'end_time': activity.endTime?.toIso8601String(),
      'evidence': await MultipartFile.fromFile(activity.evidencePath!, filename: fileName),
      '_method': 'PUT',
    });

    await _apiService.client.post('/activities/${activity.id}/finish', data: formData);
    await _localDb.saveActivity(activity, isSynced: true);
  }
}