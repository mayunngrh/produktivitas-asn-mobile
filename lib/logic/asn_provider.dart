import 'package:flutter/material.dart';
import '../data/models/asn_model.dart';
import '../data/repositories/asn_repository.dart';
import '../data/services/api_service.dart';

/// Provider for managing ASN profile state
class AsnProvider extends ChangeNotifier {
  final AsnRepository _repository;
  final ApiService _apiService;

  AsnModel? _currentAsn;
  bool _isLoading = false;
  String? _error;
  int? _totalActivitiesThisMonth;
  int? _completedActivitiesThisMonth;
  int? _workdays; // Workdays from instansi configuration

  AsnProvider()
      : _repository = AsnRepository(ApiService()),
        _apiService = ApiService();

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
  int? get workdays => _workdays; // Expose workdays

  /// Update monthly activity stats used by the dashboard
  void setMonthlyActivityStats({required int total, required int completed}) {
    _totalActivitiesThisMonth = total;
    _completedActivitiesThisMonth = completed;
    notifyListeners();
  }

  /// Fetch workdays from instansi
  Future<void> _fetchWorkdaysFromInstansi(String? instansiId) async {
    print('═══════════════════════════════════════');
    print('🔵 AsnProvider._fetchWorkdaysFromInstansi CALLED');
    print('   instansiId parameter: $instansiId');

    if (instansiId == null || instansiId.isEmpty) {
      print('⚠️ AsnProvider: No instansiId, skipping workdays fetch');
      print('═══════════════════════════════════════');
      return;
    }

    try {
      print('📡 AsnProvider: Fetching workdays from instansi $instansiId');
      print('   Calling ApiService.getInstansi("$instansiId")');

      final instansiData = await _apiService.getInstansi(instansiId);

      print('✅ AsnProvider: Got instansi data');
      print('   Data keys: ${instansiData.keys.toList()}');
      print('   Full data: $instansiData');

      final workdaysFromApi = instansiData['workdays'];

      if (workdaysFromApi != null) {
        _workdays = int.tryParse(workdaysFromApi.toString());
        print('✅ AsnProvider: Set workdays = $_workdays');
      } else {
        print('⚠️ AsnProvider: No workdays field in instansi response');
      }
      print('═══════════════════════════════════════');
    } catch (e) {
      print('❌ AsnProvider: Failed to fetch workdays from instansi: $e');
      print('═══════════════════════════════════════');
      // Keep existing workdays value or null
    }
  }

  /// Load ASN profile by ID
  Future<void> loadAsnProfile(String asnId, {String? token}) async {
    print('🔵 AsnProvider.loadAsnProfile: Loading ASN $asnId');
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _currentAsn = await _repository.getAsnById(asnId, token: token);
      print('✅ AsnProvider.loadAsnProfile: Loaded ASN profile');
      print('   ASN ID: ${_currentAsn?.id}');
      print('   ASN Name: ${_currentAsn?.name}');
      print('   ASN instansiId: ${_currentAsn?.instansiId}');

      // Fetch workdays from instansi after ASN profile is loaded
      await _fetchWorkdaysFromInstansi(_currentAsn?.instansiId);

      _error = null;
    } catch (e) {
      print('❌ AsnProvider.loadAsnProfile: Error: $e');
      _error = e.toString();
      _currentAsn = null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Load current user's ASN profile
  Future<void> loadCurrentUserAsn() async {
    print('═══════════════════════════════════════');
    print('🔵 AsnProvider.loadCurrentUserAsn STARTED');

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      print('🔵 AsnProvider: Fetching ASN profile from repository');
      _currentAsn = await _repository.getCurrentUserAsn();

      print('✅ AsnProvider: ASN profile loaded:');
      print('   ASN ID: ${_currentAsn?.id}');
      print('   ASN Name: ${_currentAsn?.name}');
      print('   Instansi ID: ${_currentAsn?.instansiId}');
      print('   Instansi Name: ${_currentAsn?.instansiName}');

      // Fetch workdays from instansi after ASN profile is loaded
      print('🔵 AsnProvider: About to fetch workdays from instansi');
      await _fetchWorkdaysFromInstansi(_currentAsn?.instansiId);
      print('🔵 AsnProvider: After _fetchWorkdaysFromInstansi, workdays = $_workdays');

      _error = null;
    } catch (e, stackTrace) {
      print('❌ AsnProvider.loadCurrentUserAsn ERROR: $e');
      print('   Stack trace: $stackTrace');
      _error = e.toString();
      _currentAsn = null;
    } finally {
      _isLoading = false;
      notifyListeners();
      print('🔵 AsnProvider.loadCurrentUserAsn FINISHED');
      print('   Final workdays value: $_workdays');
      print('═══════════════════════════════════════');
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
    _workdays = null;
    notifyListeners();
  }

  /// Clear error message
  void clearError() {
    _error = null;
    notifyListeners();
  }
}
