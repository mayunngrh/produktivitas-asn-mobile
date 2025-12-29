import 'package:flutter/material.dart';
import '../data/models/asn_model.dart';
import '../data/repositories/asn_repository.dart';
import '../data/services/api_service.dart';

/// Provider for managing ASN profile state
class AsnProvider extends ChangeNotifier {
  final AsnRepository _repository;

  AsnModel? _currentAsn;
  bool _isLoading = false;
  String? _error;
  int? _totalActivitiesThisMonth;
  int? _completedActivitiesThisMonth;

  AsnProvider() : _repository = AsnRepository(ApiService());

  // Getters
  AsnModel? get currentAsn => _currentAsn;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get hasAsn => _currentAsn != null;
  double? get nilaiTpp => _currentAsn?.nilaiTpp;
  String? get assessmentType => _currentAsn?.assessmentType;
  String get positionName => _currentAsn?.positionName ?? '-';
  String get instansiName => _currentAsn?.instansiName ?? '-';
  int? get totalActivitiesThisMonth => _totalActivitiesThisMonth;
  int? get completedActivitiesThisMonth => _completedActivitiesThisMonth;

  /// Update monthly activity stats used by the dashboard
  void setMonthlyActivityStats({required int total, required int completed}) {
    _totalActivitiesThisMonth = total;
    _completedActivitiesThisMonth = completed;
    notifyListeners();
  }

  /// Load ASN profile by ID
  Future<void> loadAsnProfile(String asnId, {String? token}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _currentAsn = await _repository.getAsnById(asnId, token: token);
      _error = null;
    } catch (e) {
      _error = e.toString();
      _currentAsn = null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Load current user's ASN profile
  Future<void> loadCurrentUserAsn() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _currentAsn = await _repository.getCurrentUserAsn();
      _error = null;
    } catch (e) {
      _error = e.toString();
      _currentAsn = null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Refresh current ASN profile
  Future<void> refreshAsnProfile() async {
    if (_currentAsn != null) {
      await loadAsnProfile(_currentAsn!.id);
    } else {
      await loadCurrentUserAsn();
    }
  }

  /// Clear ASN data (e.g., on logout)
  void clearAsn() {
    _currentAsn = null;
    _error = null;
    _isLoading = false;
    notifyListeners();
  }

  /// Clear error message
  void clearError() {
    _error = null;
    notifyListeners();
  }
}
