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
  /// Assumes the user object from /users/profile contains asnId
  Future<AsnModel?> getCurrentUserAsn() async {
    try {
      final userProfile = await _apiService.getProfile();
      final userData = userProfile['data'] ?? userProfile;

      // Check if user has an asnId
      final asnId = userData['asnId'];
      if (asnId == null) {
        return null; // User is not an ASN (might be admin)
      }

      return await getAsnById(asnId.toString());
    } catch (e) {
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

