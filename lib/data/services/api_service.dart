import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../core/config/app_config.dart';

class ApiService {
  // Use AppConfig for environment-aware base URL
  static String get baseUrl => AppConfig.baseUrl;

  late final Dio _dio;
  final _storage = const FlutterSecureStorage();

  ApiService() {
    _dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: AppConfig.connectTimeout,
      receiveTimeout: AppConfig.receiveTimeout,
      responseType: ResponseType.json,
    ));

    // Add Interceptor: This runs before every request
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        // 1. Read token from local secure storage
        final token = await _storage.read(key: 'auth_token');

        // 2. Attach to header
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
          options.headers['Accept'] = 'application/json';
        }
        return handler.next(options);
      },
      onError: (DioException e, handler) async {
        // Handle 401 Unauthorized (Token expired)
        if (e.response?.statusCode == 401) {
          await _storage.delete(key: 'auth_token');
          // Optional: You could trigger a navigation to Login screen here via a global key
        }
        return handler.next(e);
      },
    ));
  }

  // Expose the client if other repos need direct access
  Dio get client => _dio;

  // ---------------------------------------------------------------------------
  // AUTHENTICATION
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> login(String email, String password) async {
    try {
      final response = await _dio.post('/auth/login', data: {
        'usernameOrEmail': email,
        'password': password,
      });

      // Normalize response: backend may return a List or a Map
      final raw = response.data;
      final Map<String, dynamic> normalized = raw is List && raw.isNotEmpty
          ? Map<String, dynamic>.from(raw.first as Map)
          : Map<String, dynamic>.from(raw as Map);

      print("DEBUG LOGIN RESPONSE: $normalized");

      // Check for 'token' OR 'access_token'
      final token = normalized['token'] ?? normalized['access_token'];

      if (token != null) {
        await _storage.write(key: 'auth_token', value: token);
        print("DEBUG: Token saved successfully!");
      } else {
        print("DEBUG: Token was NULL! Check the key name.");
      }

      return normalized;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<void> logout() async {
    try {
      await _dio.post('/logout'); // Optional: Tell server to blacklist token
    } catch (e) {
      // Ignore network error on logout
    } finally {
      await _storage.delete(key: 'auth_token');
    }
  }

  // ---------------------------------------------------------------------------
  // ASN PROFILE
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> getAsnProfile(String asnId, {String? token}) async {
    try {
      final validToken = token ?? await _storage.read(key: 'auth_token');

      if (validToken == null) {
        throw Exception("No access token found.");
      }

      // Calls GET /asn/:id
      final response = await _dio.get(
        '/asn/$asnId',
        options: Options(
          headers: {
            'Authorization': 'Bearer $validToken',
          },
        ),
      );

      // Return the data (handle if wrapped in 'data' or returned directly)
      return response.data;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // ---------------------------------------------------------------------------
  // USER PROFILE
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> getProfile({String? token}) async {
    try {
      final validToken = token ?? await _storage.read(key: 'auth_token');
      if (validToken == null) {
        throw Exception("No access token found. Please login again.");
      }

      final response = await _dio.get(
        '/users/profile',
        options: Options(
          headers: {'Authorization': 'Bearer $validToken'},
        ),
      );

      final raw = response.data;
      // Normalize: backend might return a list
      if (raw is List && raw.isNotEmpty) {
        return Map<String, dynamic>.from(raw.first as Map);
      }
      return Map<String, dynamic>.from(raw as Map);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // ---------------------------------------------------------------------------
  // USER DETAIL BY ID
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> getUserById(String id, {String? token}) async {
    try {
      final validToken = token ?? await _storage.read(key: 'auth_token');
      if (validToken == null) {
        throw Exception("No access token found. Please login again.");
      }

      final response = await _dio.get(
        '/users/$id',
        options: Options(headers: {'Authorization': 'Bearer $validToken'}),
      );

      final raw = response.data;
      if (raw is List && raw.isNotEmpty) {
        return Map<String, dynamic>.from(raw.first as Map);
      }
      return Map<String, dynamic>.from(raw as Map);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // ---------------------------------------------------------------------------
  // WORKPLAN
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> getWorkPlans({int? page, int? limit, String? userId}) async {
    try {
      // Build endpoint: /asn/work-plan/user/:userId or /asn/work-plan if no userId
      String endpoint = '/asn/work-plan';
      if (userId != null && userId.isNotEmpty) {
        endpoint = '/asn/work-plan/user/$userId';
      }

      print('═══════════════════════════════════════');
      print('GET WORKPLANS REQUEST:');
      print('Endpoint: GET $endpoint');
      print('userId: $userId');
      print('page: $page, limit: $limit');
      print('═══════════════════════════════════════');

      final queryParams = <String, dynamic>{};
      if (page != null) queryParams['page'] = page;
      if (limit != null) queryParams['limit'] = limit;

      final response = await _dio.get(
        endpoint,
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      );

      print('═══════════════════════════════════════');
      print('GET WORKPLANS RESPONSE:');
      print('Status: ${response.statusCode}');
      print('Response type: ${response.data.runtimeType}');
      print('Response data: ${response.data}');
      print('═══════════════════════════════════════');

      // Handle both array response and wrapped response
      if (response.data is List) {
        final result = List<Map<String, dynamic>>.from(response.data);
        print('✅ Parsed ${result.length} workplans from List');
        return result;
      }
      if (response.data is Map) {
        final dataItem = response.data['data'];
        if (dataItem is List) {
          final result = List<Map<String, dynamic>>.from(dataItem);
          print('✅ Parsed ${result.length} workplans from Map[data]');
          return result;
        }
      }
      print('⚠️ No workplans found in response');
      return [];
    } on DioException catch (e) {
      print('❌ GET WORKPLANS ERROR:');
      print('Status: ${e.response?.statusCode}');
      print('Message: ${e.message}');
      print('Response: ${e.response?.data}');
      throw _handleError(e);
    }
  }

  // ---------------------------------------------------------------------------
  // ACTIVITIES - Enhanced with WorkPlan Support
  // ---------------------------------------------------------------------------

  // GET All Activities with Query Parameters
  Future<Map<String, dynamic>> getActivities({
    int? page,
    int? limit,
    String? workPlanId,
    String? dateFrom,
    String? dateTo,
    String? status,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (page != null) queryParams['page'] = page;
      if (limit != null) queryParams['limit'] = limit;
      if (workPlanId != null) queryParams['workPlanId'] = workPlanId;
      if (dateFrom != null) queryParams['dateFrom'] = dateFrom;
      if (dateTo != null) queryParams['dateTo'] = dateTo;
      if (status != null) queryParams['status'] = status;

      final response = await _dio.get('/activity', queryParameters: queryParams);

      // Handle both array response and wrapped response
      if (response.data is List) {
        return {'data': response.data, 'total': (response.data as List).length};
      }
      return response.data;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // GET Single Activity
  Future<Map<String, dynamic>> getActivity(String id) async {
    try {
      final response = await _dio.get('/activity/$id');

      // Normalize response: handle both List and Map responses
      final rawData = response.data;

      if (rawData is List) {
        if (rawData.isNotEmpty && rawData.first is Map) {
          return Map<String, dynamic>.from(rawData.first as Map);
        }
        throw Exception('Server returned empty list or invalid data structure');
      } else if (rawData is Map) {
        if (rawData.containsKey('data') && rawData['data'] is Map) {
          return Map<String, dynamic>.from(rawData['data'] as Map);
        }
        return Map<String, dynamic>.from(rawData as Map);
      }

      throw Exception('Unexpected response format: ${rawData.runtimeType}');
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // POST Clock-In (Start Activity)
  Future<Map<String, dynamic>> clockIn({
    required String title,
    required String workPlanId,
    String? description,
    String? location,
    String? notes,
  }) async {
    try {
      // Validate required fields
      if (title.trim().isEmpty) {
        throw Exception('title cannot be empty');
      }
      if (workPlanId.trim().isEmpty) {
        throw Exception('workPlanId cannot be empty');
      }

      final data = <String, dynamic>{
        'title': title.trim(),
        'workPlanId': workPlanId.trim(),
      };

      if (description != null && description.isNotEmpty) {
        data['description'] = description.trim();
      }
      if (location != null && location.isNotEmpty) {
        data['location'] = location.trim();
      }
      if (notes != null && notes.isNotEmpty) {
        data['notes'] = notes.trim();
      }

      // DEBUG: Print the full payload being sent
      print('═══════════════════════════════════════');
      print('CLOCK-IN PAYLOAD DEBUG:');
      print('Endpoint: POST /activity/clock-in');
      print('Payload JSON: $data');
      print('─────────────────────────────────────');
      print('title: "${title}" (length: ${title.length})');
      print('workPlanId: "${workPlanId}" (length: ${workPlanId.length})');
      if (description != null) print('description: "${description}" (length: ${description.length})');
      if (location != null) print('location: "${location}" (length: ${location.length})');
      if (notes != null) print('notes: "${notes}" (length: ${notes.length})');
      print('═══════════════════════════════════════');

      final response = await _dio.post('/activity/clock-in', data: data);

      print('✅ CLOCK-IN SUCCESS: ${response.statusCode}');
      print('Response type: ${response.data.runtimeType}');
      print('Response data: ${response.data}');

      // Normalize response: handle both List and Map responses
      final rawData = response.data;

      if (rawData is List) {
        // If server returns an array, take the first element
        if (rawData.isNotEmpty && rawData.first is Map) {
          print('✅ Normalized List response to Map');
          return Map<String, dynamic>.from(rawData.first as Map);
        }
        throw Exception('Server returned empty list or invalid data structure');
      } else if (rawData is Map) {
        // If it's a map, check for nested 'data' key
        if (rawData.containsKey('data') && rawData['data'] is Map) {
          return Map<String, dynamic>.from(rawData['data'] as Map);
        }
        return Map<String, dynamic>.from(rawData as Map);
      }

      throw Exception('Unexpected response format: ${rawData.runtimeType}');
    } on DioException catch (e) {
      // Enhanced error logging
      print('═══════════════════════════════════════');
      print('❌ CLOCK-IN ERROR:');
      print('Status Code: ${e.response?.statusCode}');
      print('Error Message: ${e.message}');
      print('Response Data: ${e.response?.data}');
      print('Request URL: ${e.requestOptions.uri}');
      print('Request Method: ${e.requestOptions.method}');
      print('Request Data: ${e.requestOptions.data}');
      print('Request Headers: ${e.requestOptions.headers}');
      print('═══════════════════════════════════════');
      throw _handleError(e);
    } catch (e) {
      print('❌ UNEXPECTED ERROR in clockIn: $e');
      rethrow;
    }
  }

  // POST Clock-Out (End Activity)
  Future<Map<String, dynamic>> clockOut(
    String activityId, {
    String? notes,
    String? location,
  }) async {
    try {
      final data = <String, dynamic>{};

      if (notes != null && notes.isNotEmpty) {
        data['notes'] = notes;
      }
      if (location != null && location.isNotEmpty) {
        data['location'] = location;
      }

      final response = await _dio.post('/activity/$activityId/clock-out', data: data);

      // Normalize response: handle both List and Map responses
      final rawData = response.data;

      if (rawData is List) {
        if (rawData.isNotEmpty && rawData.first is Map) {
          return Map<String, dynamic>.from(rawData.first as Map);
        }
        throw Exception('Server returned empty list or invalid data structure');
      } else if (rawData is Map) {
        if (rawData.containsKey('data') && rawData['data'] is Map) {
          return Map<String, dynamic>.from(rawData['data'] as Map);
        }
        return Map<String, dynamic>.from(rawData as Map);
      }

      throw Exception('Unexpected response format: ${rawData.runtimeType}');
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // POST Upload Evidence
  Future<Map<String, dynamic>> uploadEvidence(String activityId, File file) async {
    try {
      // Validate file size (max 10MB)
      final fileSize = await file.length();
      if (fileSize > 10 * 1024 * 1024) {
        throw Exception('File size exceeds 10MB limit');
      }

      // Validate file type
      final fileName = file.path.split('/').last.toLowerCase();
      final isValidType = fileName.endsWith('.jpg') ||
          fileName.endsWith('.jpeg') ||
          fileName.endsWith('.png') ||
          fileName.endsWith('.pdf');

      if (!isValidType) {
        throw Exception('Only JPEG, PNG, and PDF files are allowed');
      }

      // Prepare multipart form data
      FormData formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          file.path,
          filename: fileName,
        ),
      });

      final response = await _dio.post(
        '/activity/$activityId/upload-evidence',
        data: formData,
        options: Options(
          headers: {
            'Content-Type': 'multipart/form-data',
          },
        ),
      );

      // Normalize response: handle both List and Map responses
      final rawData = response.data;

      if (rawData is List) {
        if (rawData.isNotEmpty && rawData.first is Map) {
          return Map<String, dynamic>.from(rawData.first as Map);
        }
        throw Exception('Server returned empty list or invalid data structure');
      } else if (rawData is Map) {
        if (rawData.containsKey('data') && rawData['data'] is Map) {
          return Map<String, dynamic>.from(rawData['data'] as Map);
        }
        return Map<String, dynamic>.from(rawData as Map);
      }

      throw Exception('Unexpected response format: ${rawData.runtimeType}');
    } on DioException catch (e) {
      // Handle 413 Payload Too Large
      if (e.response?.statusCode == 413) {
        throw Exception('File size exceeds server limit');
      }
      throw _handleError(e);
    }
  }

  // GET Activity Stats/Summary
  Future<Map<String, dynamic>> getActivityStats() async {
    try {
      final response = await _dio.get('/activity/stats/summary');
      return response.data['data'] ?? response.data;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // PATCH Update Activity
  Future<Map<String, dynamic>> updateActivity(
    String activityId,
    Map<String, dynamic> updates,
  ) async {
    try {
      final response = await _dio.patch('/activity/$activityId', data: updates);

      // Normalize response: handle both List and Map responses
      final rawData = response.data;

      if (rawData is List) {
        if (rawData.isNotEmpty && rawData.first is Map) {
          return Map<String, dynamic>.from(rawData.first as Map);
        }
        throw Exception('Server returned empty list or invalid data structure');
      } else if (rawData is Map) {
        if (rawData.containsKey('data') && rawData['data'] is Map) {
          return Map<String, dynamic>.from(rawData['data'] as Map);
        }
        return Map<String, dynamic>.from(rawData as Map);
      }

      throw Exception('Unexpected response format: ${rawData.runtimeType}');
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // POST Create Activity manually
  Future<Map<String, dynamic>> createActivity({
    required String workPlanId,
    String? description,
    String? activityType,
    String? status,
    String? notes,
    String? location,
    String? startDate,
    String? endDate,
  }) async {
    try {
      final data = <String, dynamic>{
        'workPlanId': workPlanId,
      };
      if (description != null && description.isNotEmpty) data['description'] = description;
      if (activityType != null && activityType.isNotEmpty) data['activityType'] = activityType;
      if (status != null && status.isNotEmpty) data['status'] = status;
      if (notes != null && notes.isNotEmpty) data['notes'] = notes;
      if (location != null && location.isNotEmpty) data['location'] = location;
      if (startDate != null && startDate.isNotEmpty) data['startDate'] = startDate;
      if (endDate != null && endDate.isNotEmpty) data['endDate'] = endDate;

      final response = await _dio.post('/activity', data: data);
      return response.data['data'] ?? response.data;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // GET Activities by Work Plan
  Future<Map<String, dynamic>> getActivitiesByWorkPlan(
    String workPlanId, {
    int? page,
    int? limit,
    String? startDate,
    String? endDate,
    String? status,
    String? activityType,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (page != null) queryParams['page'] = page;
      if (limit != null) queryParams['limit'] = limit;
      if (startDate != null) queryParams['startDate'] = startDate;
      if (endDate != null) queryParams['endDate'] = endDate;
      if (status != null) queryParams['status'] = status;
      if (activityType != null) queryParams['activityType'] = activityType;

      final response = await _dio.get('/activity/work-plan/$workPlanId', queryParameters: queryParams);
      if (response.data is List) {
        return {'data': response.data, 'total': (response.data as List).length};
      }
      return response.data;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // POST Reject Activity Verification
  Future<Map<String, dynamic>> rejectActivityVerification(
    String activityId, {
    String? notes,
  }) async {
    try {
      final data = <String, dynamic>{};
      if (notes != null && notes.isNotEmpty) data['notes'] = notes;

      final response = await _dio.post('/activity/$activityId/reject-verification', data: data);
      return response.data['data'] ?? response.data;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // ---------------------------------------------------------------------------
  // VALIDATOR ENDPOINTS
  // ---------------------------------------------------------------------------

  /// GET /validator/activities?limit=&offset=
  /// Returns a paginated list of activities pending verification
  Future<Map<String, dynamic>> getValidatorPendingActivities({int? limit, int? offset}) async {
    try {
      final queryParams = <String, dynamic>{};
      if (limit != null) queryParams['limit'] = limit;
      if (offset != null) queryParams['offset'] = offset;

      final response = await _dio.get('/validator/activities', queryParameters: queryParams.isNotEmpty ? queryParams : null);

      // Normalize response: handle both List and Map responses
      if (response.data is List) {
        return {'data': response.data, 'total': (response.data as List).length};
      }
      return response.data;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// POST /validator/activities/:id/approve
  Future<Map<String, dynamic>> approveActivityValidator(String activityId, {String? reason}) async {
    try {
      final data = <String, dynamic>{};
      if (reason != null && reason.isNotEmpty) data['reason'] = reason;

      final response = await _dio.post('/validator/activities/$activityId/approve', data: data);
      return response.data['data'] ?? response.data;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// POST /validator/activities/:id/reject
  Future<Map<String, dynamic>> rejectActivityValidator(String activityId, {required String reason}) async {
    try {
      final data = <String, dynamic>{'reason': reason};

      final response = await _dio.post('/validator/activities/$activityId/reject', data: data);
      return response.data['data'] ?? response.data;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// GET /validator/dashboard
  Future<Map<String, dynamic>> getValidatorDashboard() async {
    try {
      final response = await _dio.get('/validator/dashboard');
      return response.data['data'] ?? response.data;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // START Activity (Legacy support - maps to clock-in)
  Future<Map<String, dynamic>> startActivity(Map<String, dynamic> data) async {
    try {
      // Try new clock-in endpoint first
      return await clockIn(
        workPlanId: data['workPlanId'] ?? data['work_plan_id'] ?? '',
        description: data['description'],
        location: data['location'],
        notes: data['notes'], title: '',
      );
    } catch (e) {
      // Fallback to old endpoint if it exists
      try {
        final response = await _dio.post('/activities/start', data: data);
        return response.data['data'] ?? response.data;
      } on DioException catch (e) {
        throw _handleError(e);
      }
    }
  }

  // FINISH Activity (Legacy support - With Image Upload)
  Future<Map<String, dynamic>> finishActivity(String id, File imageFile, String endTime) async {
    try {
      // First clock out
      await clockOut(id);

      // Then upload evidence
      return await uploadEvidence(id, imageFile);
    } catch (e) {
      // Fallback to old endpoint
      try {
        String fileName = imageFile.path.split('/').last;

        FormData formData = FormData.fromMap({
          'status': 'done',
          'end_time': endTime,
          'evidence': await MultipartFile.fromFile(
            imageFile.path,
            filename: fileName,
          ),
          '_method': 'PUT',
        });

        final response = await _dio.post('/activities/$id/finish', data: formData);
        return response.data['data'] ?? response.data;
      } on DioException catch (e) {
        throw _handleError(e);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // ERROR HELPER
  // ---------------------------------------------------------------------------
  String _handleError(DioException e) {
    // ⚠️ PRINT THE REAL ERROR TO CONSOLE
    print("DEBUG ERROR: ${e.message}");
    print("DEBUG TYPE: ${e.type}");
    print("DEBUG ERROR OBJECT: ${e.error}");

    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return "Koneksi internet lambat/terputus.";
    }

    if (e.response != null) {
      return e.response?.data['message'] ?? "Terjadi kesalahan pada server.";
    }

    // Pass the real error message if available, otherwise generic
    return e.message ?? "Tidak dapat terhubung ke server.";
  }
}