import '../models/asn_model.dart';
import '../services/api_service.dart';

/// Repository for managing ASN (Civil Servant) data
class AsnRepository {
  final ApiService _apiService;

  AsnRepository(this._apiService);

  /// Get ASN profile by ID
  ///
  /// Fetches ASN information from GET /asn/:id endpoint
  ///
  /// Parameters:
  /// - [asnId]: The ID of the ASN to retrieve
  /// - [token]: Optional authentication token (uses stored token if not provided)
  ///
  /// Returns: [AsnModel] with ASN information
  ///
  /// Throws: Exception if fetch fails or ASN not found
  Future<AsnModel> getAsnById(String asnId, {String? token}) async {
    try {
      final response = await _apiService.getAsnProfile(asnId, token: token);

      // Handle different response formats
      final asnData = response['data'] ?? response;

      return AsnModel.fromJson(asnData);
    } catch (e) {
      throw Exception('Failed to fetch ASN profile: $e');
    }
  }

  /// Get current user's ASN profile
  ///
  /// Fetches the ASN profile for the currently logged-in user
  /// Uses the asn object from /users/profile which already contains full ASN data
  Future<AsnModel?> getCurrentUserAsn() async {
    try {
      final userProfile = await _apiService.getProfile();
      final userData = userProfile['data'] ?? userProfile;

      print('DEBUG AsnRepository.getCurrentUserAsn: Got user profile');
      print('   User data keys: ${userData.keys.toList()}');
      print('   Has asnId: ${userData.containsKey('asnId')}');
      print('   Has asn: ${userData.containsKey('asn')}');

      // Check if user has an asn object (contains full ASN data)
      if (userData['asn'] != null && userData['asn'] is Map) {
        print('DEBUG AsnRepository: Using asn object from user profile');
        final asnData = Map<String, dynamic>.from(userData['asn']);
        print('   ASN data keys: ${asnData.keys.toList()}');
        print('   ASN instansiId: ${asnData['instansiId']}');
        return AsnModel.fromJson(asnData);
      }

      // Fallback: if asn object is not present, try using asnId
      final asnId = userData['asnId'];
      if (asnId == null) {
        print('DEBUG AsnRepository: No asn or asnId found, user is not an ASN');
        return null; // User is not an ASN (might be admin)
      }

      print('DEBUG AsnRepository: Falling back to getAsnById($asnId)');
      return await getAsnById(asnId.toString());
    } catch (e) {
      print('ERROR AsnRepository.getCurrentUserAsn: $e');
      throw Exception('Failed to fetch current user ASN profile: $e');
    }
  }

  /// Validate if ASN ID exists
  ///
  /// Quick check to see if an ASN ID is valid
  Future<bool> isValidAsnId(String asnId) async {
    try {
      await getAsnById(asnId);
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Get ASN profile with caching
  ///
  /// This is a helper method that could be enhanced with local caching
  /// to reduce API calls
  Future<AsnModel> getAsnByIdCached(String asnId, {String? token, Duration? maxAge}) async {
    // TODO: Implement caching logic if needed
    // For now, just fetch directly
    return await getAsnById(asnId, token: token);
  }
}

