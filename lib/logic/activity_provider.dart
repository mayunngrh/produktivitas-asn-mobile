import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:io';

import '../data/models/activity_model.dart';
import '../data/models/workplan_model.dart';
import '../data/repositories/activity_repository.dart';
import '../data/services/api_service.dart';

class ActivityProvider extends ChangeNotifier {
  // --- DEPENDENCIES ---
  final ActivityRepository _repository;

  // Optimized Constructor: create ActivityRepository with a shared ApiService
  ActivityProvider() : _repository = ActivityRepository(ApiService()) {
    // Attempt to load activities on startup
    loadActivities();
    // Note: loadWorkPlans() should be called with userId after login
    fetchUserLocation();
  }

  // --- LOCATION SECTION ---
  String _currentAddress = "Mencari lokasi...";
  Position? _currentPosition;
  bool _isLocationFetched = false;
  String get currentAddress => _currentAddress;
  Position? get currentPosition => _currentPosition;

  // --- ACTIVITY DATA SECTION ---
  List<ActivityModel> _activities = [];
  bool _isLoading = false;
  String? _error;
  Map<String, dynamic>? _activityStats;

  // --- WORKPLAN DATA SECTION ---
  List<WorkPlanModel> _workplans = [];
  bool _isWorkplansLoading = false;
  String? _workplansError;

  List<ActivityModel> get activities => List.unmodifiable(_activities);
  bool get isLoading => _isLoading;
  String? get error => _error;
  Map<String, dynamic>? get activityStats => _activityStats;
  List<WorkPlanModel> get workplans => List.unmodifiable(_workplans);
  bool get isWorkplansLoading => _isWorkplansLoading;
  String? get workplansError => _workplansError;

  // Getters for filtered activities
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
      _error = "Location Error: $e";
      print(_error);
      notifyListeners();
    }
  }

  Future<void> refreshLocation() async {
    _isLocationFetched = false;
    await fetchUserLocation();
  }

  String? getLocationString() {
    if (_currentPosition != null) {
      return "${_currentPosition!.latitude},${_currentPosition!.longitude}";
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // 1B. WORKPLAN LOGIC
  // ---------------------------------------------------------------------------

  Future<void> loadWorkPlans({int? page, int? limit, String? userId}) async {
    _isWorkplansLoading = true;
    _workplansError = null;
    notifyListeners();

    try {
      final endpoint = userId != null ? '/asn/work-plan/user/$userId' : '/asn/work-plan';
      print('DEBUG: Loading workplans from endpoint: $endpoint');

      final rawData = await _repository.getWorkPlans(page: page, limit: limit, userId: userId);
      _workplans = rawData.map((json) => WorkPlanModel.fromJson(json)).toList();
      _workplansError = null;
      print('DEBUG: Successfully loaded ${_workplans.length} workplans for user: $userId');
    } catch (e) {
      _workplansError = e.toString();
      print('ERROR: Failed to load workplans: $e');
    } finally {
      _isWorkplansLoading = false;
      notifyListeners();
    }
  }

  WorkPlanModel? getWorkPlanById(String id) {
    try {
      return _workplans.firstWhere((wp) => wp.id == id);
    } catch (e) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // 2. ACTIVITY LOGIC - ENHANCED
  // ---------------------------------------------------------------------------

  Future<void> loadActivities({
    int? page,
    int? limit,
    String? workPlanId,
    String? dateFrom,
    String? dateTo,
    String? status,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _activities = await _repository.getActivities(
        page: page,
        limit: limit,
        workPlanId: workPlanId,
        dateFrom: dateFrom,
        dateTo: dateTo,
        status: status,
      );
    } catch (e) {
      _error = "Error loading activities: $e";
      print(_error);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadActivityStats() async {
    try {
      _activityStats = await _repository.getActivityStats();
      notifyListeners();
    } catch (e) {
      _error = "Error loading stats: $e";
      print(_error);
    }
  }

  /// Clock In - Start a new activity
  Future<ActivityModel?> clockIn({
    required String title,
    required String workPlanId,
    String? description,
    String? notes,
  }) async {
    try {
      _error = null;
      _isLoading = true;
      notifyListeners();

      final location = getLocationString();

      final newActivity = await _repository.clockIn(
        title: title,
        workPlanId: workPlanId,
        description: description,
        location: location,
        notes: notes,
      );

      _activities.insert(0, newActivity);
      await loadActivityStats();

      _isLoading = false;
      notifyListeners();

      return newActivity;
    } catch (e) {
      _error = "Clock In Error: $e";
      print(_error);
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  /// Clock Out - End an activity
  Future<ActivityModel?> clockOut(
    String activityId, {
    String? notes,
  }) async {
    try {
      _error = null;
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

      await loadActivityStats();

      _isLoading = false;
      notifyListeners();

      return updatedActivity;
    } catch (e) {
      _error = "Clock Out Error: $e";
      print(_error);
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  /// Upload Evidence for an activity
  Future<ActivityModel?> uploadEvidence(String activityId, File file) async {
    try {
      _error = null;
      _isLoading = true;
      notifyListeners();

      final updatedActivity = await _repository.uploadEvidence(activityId, file);

      final index = _activities.indexWhere((a) => a.id == activityId);
      if (index != -1) {
        _activities[index] = updatedActivity;
      }

      _isLoading = false;
      notifyListeners();

      return updatedActivity;
    } catch (e) {
      _error = "Upload Evidence Error: $e";
      print(_error);
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  /// Get single activity by ID
  Future<ActivityModel?> getActivity(String id) async {
    try {
      return await _repository.getActivity(id);
    } catch (e) {
      _error = "Error getting activity: $e";
      print(_error);
      return null;
    }
  }

  /// Get activity from local list
  ActivityModel? getActivityById(String id) {
    try {
      return _activities.firstWhere((a) => a.id == id);
    } catch (e) {
      return null;
    }
  }

  /// Validator: Load pending verification activities
  Future<void> loadValidatorPendingActivities({int? limit, int? offset}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final pending = await _repository.getValidatorPendingActivities(limit: limit, offset: offset);
      // Replace current activities list with pending list for validator view
      _activities = pending;
      _error = null;
    } catch (e) {
      _error = 'Failed to load pending verifications: $e';
      print(_error);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Validator: Approve activity
  Future<bool> approveActivityAsValidator(String activityId, {String? reason}) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      final updated = await _repository.approveActivityAsValidator(activityId, reason: reason);

      final idx = _activities.indexWhere((a) => a.id == activityId);
      if (idx != -1) {
        _activities[idx] = updated;
      }

      await loadActivityStats();
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'Error approving activity: $e';
      print(_error);
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Validator: Reject activity
  Future<bool> rejectActivityAsValidator(String activityId, {required String reason}) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      final updated = await _repository.rejectActivityAsValidator(activityId, reason: reason);

      final idx = _activities.indexWhere((a) => a.id == activityId);
      if (idx != -1) {
        _activities[idx] = updated;
      }

      await loadActivityStats();
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'Error rejecting activity: $e';
      print(_error);
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Validator: Get dashboard summary
  Future<void> loadValidatorDashboard() async {
    try {
      final dash = await _repository.getValidatorDashboard();
      // Store in activityStats for now
      _activityStats = dash;
      notifyListeners();
    } catch (e) {
      _error = 'Failed to load validator dashboard: $e';
      print(_error);
    }
  }

  // ---------------------------------------------------------------------------
  // 3. LEGACY METHODS (For backward compatibility)
  // ---------------------------------------------------------------------------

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

  // ---------------------------------------------------------------------------
  // 4. UTILITY METHODS
  // ---------------------------------------------------------------------------

  void clearError() {
    _error = null;
    notifyListeners();
  }

  Future<void> refreshAll() async {
    await Future.wait([
      loadActivities(),
      loadActivityStats(),
      refreshLocation(),
    ]);
  }

  Future<void> syncActivities() async {
    try {
      await _repository.syncUnsyncedActivities();
      await loadActivities();
    } catch (e) {
      _error = "Sync Error: $e";
      print(_error);
      notifyListeners();
    }
  }
}

