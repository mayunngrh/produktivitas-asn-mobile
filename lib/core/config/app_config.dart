/// Environment Configuration
/// Manages API base URLs and environment-specific settings
class AppConfig {
  // Environment Type
  static const Environment environment = Environment.production;

  // Base URLs
  // static const String productionBaseUrl = 'https://produktivitas-asn-production.up.railway.app';
  static const String productionBaseUrl = 'https://diaproasn.morowaliutarakab.go.id/api';
  static const String developmentBaseUrl = 'http://localhost:3000';

  // Object Storage Base URL (replaces Cloudinary)
  static const String storageBaseUrl = 'https://storageproasn.morowaliutarakab.go.id';

  // Get current base URL based on environment
  static String get baseUrl {
    switch (environment) {
      case Environment.production:
        return productionBaseUrl;
      case Environment.development:
        return developmentBaseUrl;
    }
  }

  // API Timeout settings
  static const Duration connectTimeout = Duration(seconds: 60);
  static const Duration receiveTimeout = Duration(seconds: 30);

  // File Upload Settings
  static const int maxFileSize = 10 * 1024 * 1024; // 10MB
  static const List<String> allowedFileExtensions = ['jpg', 'jpeg', 'png', 'pdf'];

  // Security Settings
  static const String tokenKey = 'auth_token';
  static const String refreshTokenKey = 'refresh_token';

  // Activity list pagination
  // Page-size hint sent when loading the full personal activity list. The
  // actual page size is discovered from the first server response, so this
  // works whether or not the backend caps `limit`. maxPages is a hard ceiling
  // that stops a misbehaving backend from looping forever.
  static const int activityFetchPageSize = 100;
  static const int activityMaxPages = 50;

  // Feature Flags
  static const bool enableOfflineMode = true;
  static const bool enableLocationTracking = true;
  static const bool enableBackgroundSync = true;
}

enum Environment {
  production,
  development,
}

