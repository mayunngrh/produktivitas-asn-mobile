import 'package:flutter/material.dart';
import '../data/services/api_service.dart';
import '../core/utils/phone_number.dart';

class AuthProvider extends ChangeNotifier {
  // --- DEPENDENCIES ---
  final ApiService _apiService;

  AuthProvider(this._apiService);

  // --- USER DATA ---
  String? _userId;
  String _userName = "Loading...";
  String _userJob = "-";
  String _userOpd = "-";
  String _userEmail = "-";
  String _userNip = "-";
  String _userPhone = "-";
  String _userJobType = "-"; // NEW: Track assessment type (ASSESS, ASSESS_AND_ASSESSED)
  double? _userTppValue; // NEW: Base TPP from ASN (nilaiTpp)

  // Getters
  String? get userId => _userId;
  String get userName => _userName;
  String get userJob => _userJob;
  String get userOpd => _userOpd;
  String get userEmail => _userEmail;
  String get userNip => _userNip;
  String get userPhone => _userPhone;
  String get userJobType => _userJobType; // NEW
  double? get userTppValue => _userTppValue; // NEW

  // --- AUTH STATE ---
  bool _isLoading = false;
  bool _isAuthenticated = false;
  String? _error;

  bool get isLoading => _isLoading;
  bool get isAuthenticated => _isAuthenticated;
  String? get error => _error;

  // ---------------------------------------------------------------------------
  // 1. DATA MAPPING (From /users/:id Response)
  // ---------------------------------------------------------------------------

  void _mapUserData(Map<String, dynamic> json) {
    // 1. User ID
    _userId = (json['id'] ?? json['userId'])?.toString();

    // 2. Name (fullName prioritized)
    _userName = json['fullName'] ?? json['name'] ?? json['username'] ?? "User";

    // 3. Job / Jabatan with broader fallbacks
    if (json['jabatan'] is Map && json['jabatan']['nama'] != null) {
      _userJob = json['jabatan']['nama'];
    } else {
      _userJob = json['jobTitle'] ??
                 json['position'] ??
                 json['jabatanName'] ??
                 json['positionName'] ??
                 json['jabatan'] ??
                 "-";
    }

    // 4. OPD / Instansi with broader fallbacks
    if (json['instansi'] is Map && json['instansi']['nama'] != null) {
      _userOpd = json['instansi']['nama'];
    } else {
      _userOpd = json['instansiName'] ??
                 json['instansiNama'] ??
                 json['departement'] ??
                 json['department'] ??
                 json['opd'] ??
                 json['organization'] ??
                 json['instansi'] ??
                 "-";
    }

    // 5. Email & NIP
    _userEmail = json['email'] ?? "-";
    _userNip = json['nip'] ?? "-";
    final asn = json['asn'];
    final phone = asn is Map ? asn['phoneNumber'] : null;
    final phoneText = normalizeIndonesianPhone(phone) ?? '';
    _userPhone = phoneText.isEmpty ? '-' : phoneText;

    // 6. Job Type / Assessment Type (for verifier/assessor role)
    _userJobType = json['assess_type'] ??
                   json['assessType'] ??
                   json['assessmentType'] ??
                   json['jobType'] ??
                   json['role'] ??
                   "-";

    // Map Base TPP (nilaiTpp) from ASN
    // Accept various shapes: direct field or nested under 'asn'
    try {
      if (json['nilaiTpp'] != null) {
        final v = json['nilaiTpp'];
        _userTppValue = v is num ? v.toDouble() : double.tryParse(v.toString());
      } else if (json['asn'] is Map && (json['asn'] as Map).containsKey('nilaiTpp')) {
        final v = (json['asn'] as Map)['nilaiTpp'];
        _userTppValue = v is num ? v.toDouble() : double.tryParse(v.toString());
      }
    } catch (_) {
      _userTppValue = _userTppValue; // keep previous if parsing fails
    }

    print("DEBUG: Mapped userJobType: $_userJobType");
  }

  // ---------------------------------------------------------------------------
  // 2. AUTH FLOW
  // ---------------------------------------------------------------------------

  Future<bool> login(String email, String password) async {
    try {
      _setLoading(true);

      // Step A: Login & Get Token
      final loginResponse = await _apiService.login(email, password);
      final token = loginResponse['access_token'] ?? loginResponse['token'];

      // Step B: Get ID first (usually via /profile or checking login response)
      // We need the ID to call /users/:id
      String? targetUserId;

      // Check if login response already has user data
      if (loginResponse.containsKey('user')) {
        targetUserId = loginResponse['user']['id']?.toString();
      }

      // If ID not in login response, fetch lightweight profile to find it
      if (targetUserId == null) {
        final profileRes = await _apiService.getProfile(token: token);
        final profileData = _normalizeResponse(profileRes);
        targetUserId = (profileData['id'] ?? profileData['userId'])?.toString();
      }

      // Step C: CRITICAL - Fetch full data from /users/:id
      if (targetUserId != null) {
        await _fetchFullUserDetails(targetUserId, token: token);
      } else {
        throw Exception("Could not retrieve User ID.");
      }

      _isAuthenticated = true;
      _setLoading(false);
      return true;
    } catch (e) {
      _handleError("username/password salah", e);
      _setLoading(false);
      return false;
    }
  }

  Future<void> fetchUserProfile() async {
    try {
      // 1. Get ID from basic profile
      final profileRes = await _apiService.getProfile();
      final profileData = _normalizeResponse(profileRes);
      final id = (profileData['id'] ?? profileData['userId'])?.toString();

      // 2. Call /users/:id to get the real data
      if (id != null) {
        await _fetchFullUserDetails(id);
      }
      notifyListeners();
    } catch (e) {
      print("Refresh Error: $e");
    }
  }

  // ---------------------------------------------------------------------------
  // 3. CORE LOGIC: GET /users/:id
  // ---------------------------------------------------------------------------

  Future<void> _fetchFullUserDetails(String id, {String? token}) async {
    print("DEBUG: Fetching full details from /users/$id");

    // Call the specific endpoint
    final response = await _apiService.getUserById(id, token: token);

    // Safety check: Ensure we handle { data: ... } or [...] or {...}
    final Map<String, dynamic> userData = _normalizeResponse(response);

    // Map the result to our variables
    _mapUserData(userData);
  }

  // ---------------------------------------------------------------------------
  // 4. HELPERS
  // ---------------------------------------------------------------------------

  // Safely extracts a Map from various API response formats
  Map<String, dynamic> _normalizeResponse(dynamic response) {
    if (response == null) return {};

    dynamic data = response;

    // Unwrap { "data": ... }
    if (data is Map && data.containsKey('data')) {
      data = data['data'];
    }

    // Unwrap [ ... ] -> take first item
    if (data is List) {
      if (data.isNotEmpty) {
        data = data.first;
      } else {
        return {};
      }
    }

    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    return {};
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _handleError(String title, Object e) {
    _error = "$title: $e";
    print(_error);
  }

  Future<void> logout() async {
    try {
      await _apiService.logout();
    } catch (_) {}
    _isAuthenticated = false;
    _userId = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 5. SESSION RESTORATION
  // ---------------------------------------------------------------------------

  /// Restores authentication session from stored token.
  /// Returns true if session was successfully restored, false otherwise.
  Future<bool> restoreSession() async {
    try {
      print('DEBUG restoreSession: Attempting to restore session from stored token...');

      // Fetch profile using existing token (Dio interceptor auto-attaches it)
      final profileRes = await _apiService.getProfile();
      final profileData = _normalizeResponse(profileRes);
      final id = (profileData['id'] ?? profileData['userId'])?.toString();

      if (id == null) {
        print('DEBUG restoreSession: No user ID found in profile response');
        return false;
      }

      print('DEBUG restoreSession: Found user ID: $id, fetching full details...');

      // Fetch full user details
      await _fetchFullUserDetails(id);

      _isAuthenticated = true;
      print('DEBUG restoreSession: Session restored successfully for user $_userName ($_userId)');
      notifyListeners();
      return true;
    } catch (e) {
      print('DEBUG restoreSession: Failed to restore session: $e');
      // Token might be expired or invalid; clear it
      _isAuthenticated = false;
      _userId = null;
      return false;
    }
  }
}