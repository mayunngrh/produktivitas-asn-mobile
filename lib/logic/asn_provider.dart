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
    notifyListeners();
  }

  /// Clear error message
  void clearError() {
    _error = null;
    notifyListeners();
  }
}
