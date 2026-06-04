import 'package:flutter/material.dart';
import '../data/models/activity_model.dart';
import '../data/models/verification_status_model.dart';
import '../data/repositories/activity_repository.dart';
import '../data/services/api_service.dart';

class ValidatorProvider extends ChangeNotifier {
  final ActivityRepository _repository;
  final ApiService api;

  ValidatorProvider({ApiService? apiService}) : api = apiService ?? ApiService(), _repository = ActivityRepository(apiService ?? ApiService());

  bool _loading = false;
  bool get loading => _loading;

  List<ActivityModel> _pending = [];
  List<ActivityModel> get pendingActivities => _pending;

  Map<String, dynamic> _dashboard = {};
  Map<String, dynamic> get dashboard => _dashboard;

  List<VerificationStatusModel> assignees = [];

  String? _error;
  String? get error => _error;

  Future<void> fetchPendingActivities({int limit = 50, int offset = 0}) async {
    try {
      _loading = true;
      notifyListeners();
      final items = await _repository.getValidatorPendingActivities(limit: limit, offset: offset);
      _pending = items;
      _error = null;
    } catch (e) {
      _error = e.toString();
      _pending = [];
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  // Hard ceiling so a misbehaving backend can't spin forever.
  static const int _assigneesMaxPages = 50;

  Future<void> fetchValidatorAssignees({int pageSize = 50, int offset = 0}) async {
    try {
      _loading = true;
      notifyListeners();

      final collected = <VerificationStatusModel>[];
      var currentOffset = offset;
      var pagesFetched = 0;
      while (pagesFetched < _assigneesMaxPages) {
        final page = await _repository.getValidatorAssignees(
          limit: pageSize,
          offset: currentOffset,
        );
        if (page.isEmpty) break;
        collected.addAll(page);
        pagesFetched += 1;
        // Short page = last page.
        if (page.length < pageSize) break;
        currentOffset += page.length;
      }

      assignees = collected;
      _error = null;
    } catch (e) {
      _error = e.toString();
      assignees = [];
    } finally {
      _loading = false;
      notifyListeners();
    }
  }


  Future<void> approveActivity(String id, {String? reason}) async {
    try {
      _loading = true;
      notifyListeners();
      final updated = await _repository.approveActivityAsValidator(id, reason: reason);
      // Update local list if present
      final idx = _pending.indexWhere((a) => a.id == updated.id);
      if (idx != -1) {
        _pending.removeAt(idx);
      }
      _error = null;
    } catch (e) {
      _error = e.toString();
      rethrow;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> rejectActivity(String id, {required String reason}) async {
    try {
      _loading = true;
      notifyListeners();
      final updated = await _repository.rejectActivityAsValidator(id, reason: reason);
      final idx = _pending.indexWhere((a) => a.id == updated.id);
      if (idx != -1) {
        _pending.removeAt(idx);
      }
      _error = null;
    } catch (e) {
      _error = e.toString();
      rethrow;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> fetchDashboardStats() async {
    try {
      _loading = true;
      notifyListeners();
      final stats = await _repository.getValidatorDashboard();
      _dashboard = stats;
      _error = null;
    } catch (e) {
      _error = e.toString();
      _dashboard = {};
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}

