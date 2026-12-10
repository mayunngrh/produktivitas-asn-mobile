import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as path;

import '../../core/config/app_config.dart';
import '../../core/utils/evidence_image.dart';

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

        // Debug: log outgoing request info (redact Authorization value)
        try {
          final redactedHeaders = Map.of(options.headers);
          if (redactedHeaders.containsKey('Authorization')) {
            redactedHeaders['Authorization'] = 'REDACTED';
          }
          print('➡️ HTTP ${options.method} ${options.path}');
          print('   Headers: $redactedHeaders');
          // Print body if present (avoid large binary prints)
          if (options.data != null) {
            try {
              print('   Body: ${options.data}');
            } catch (_) {}
          }
        } catch (_) {}

        return handler.next(options);
      },
      onResponse: (response, handler) {
        // Debug: log incoming response for easier diagnosis
        try {
          print('⬅️ HTTP ${response.statusCode} ${response.requestOptions.method} ${response.requestOptions.path}');
          print('   Response data: ${response.data}');
        } catch (_) {}
        return handler.next(response);
      },
      onError: (DioException e, handler) async {
        // Handle 401 Unauthorized (Token expired)
        if (e.response?.statusCode == 401) {
          await _storage.delete(key: 'auth_token');
          // Optional: You could trigger a navigation to Login screen here via a global key
        }

        // Debug: log error info
        try {
          print('❌ HTTP ERROR ${e.response?.statusCode} ${e.requestOptions.method} ${e.requestOptions.path}');
          print('   Error message: ${e.message}');
          print('   Response body: ${e.response?.data}');
        } catch (_) {}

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
  // INSTANSI (INSTITUTION)
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> getInstansi(String instansiId) async {
    try {
      print('═══════════════════════════════════════');
      print('🔵 ApiService.getInstansi CALLED');
      print('   Endpoint: GET /instansi/$instansiId');

      final response = await _dio.get('/instansi/$instansiId');

      print('✅ ApiService.getInstansi: Got response');
      print('   Status code: ${response.statusCode}');
      print('   Response type: ${response.data.runtimeType}');

      // Normalize response: handle both List and Map responses
      final rawData = response.data;
      print('   Raw data: $rawData');

      if (rawData is List) {
        if (rawData.isNotEmpty && rawData.first is Map) {
          final result = Map<String, dynamic>.from(rawData.first as Map);
          print('✅ ApiService.getInstansi: Returning first item from List');
          print('   Result keys: ${result.keys.toList()}');
          print('   workdays: ${result['workdays']}');
          print('═══════════════════════════════════════');
          return result;
        }
        throw Exception('Server returned empty list or invalid data structure');
      } else if (rawData is Map) {
        // Check if wrapped in 'data' key
        if (rawData.containsKey('data') && rawData['data'] is Map) {
          final result = Map<String, dynamic>.from(rawData['data'] as Map);
          print('✅ ApiService.getInstansi: Returning unwrapped data');
          print('   Result keys: ${result.keys.toList()}');
          print('   workdays: ${result['workdays']}');
          print('═══════════════════════════════════════');
          return result;
        }
        // Return Map directly if not wrapped
        final result = Map<String, dynamic>.from(rawData);
        print('✅ ApiService.getInstansi: Returning Map directly');
        print('   Result keys: ${result.keys.toList()}');
        print('   workdays: ${result['workdays']}');
        print('═══════════════════════════════════════');
        return result;
      }

      throw Exception('Unexpected response format: ${rawData.runtimeType}');
    } on DioException catch (e) {
      print('❌ ApiService.getInstansi: DioException');
      print('   Status: ${e.response?.statusCode}');
      print('   Message: ${e.message}');
      print('   Response body: ${e.response?.data}');
      print('═══════════════════════════════════════');
      throw _handleError(e);
    } catch (e, stackTrace) {
      print('❌ ApiService.getInstansi: Unexpected error: $e');
      print('   Stack trace: $stackTrace');
      print('═══════════════════════════════════════');
      rethrow;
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
    String? userId,
    String? asnId,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (page != null) queryParams['page'] = page;
      if (limit != null) queryParams['limit'] = limit;
      if (workPlanId != null) queryParams['workPlanId'] = workPlanId;
      if (dateFrom != null) queryParams['dateFrom'] = dateFrom;
      if (dateTo != null) queryParams['dateTo'] = dateTo;
      if (status != null) queryParams['status'] = status;
      if (userId != null) queryParams['userId'] = userId;
      if (asnId != null) queryParams['asnId'] = asnId;

      print('DEBUG getActivities: Query params: $queryParams');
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
        // Check if wrapped in 'data' key
        if (rawData.containsKey('data') && rawData['data'] is Map) {
          return Map<String, dynamic>.from(rawData['data'] as Map);
        }
        // Return Map directly if not wrapped
        return Map<String, dynamic>.from(rawData);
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
    String shiftType = 'REGULER',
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
        'shiftType': shiftType,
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
        // If it's a map, prefer unwrapping 'data' when present, otherwise return the map directly
        final dataField = rawData['data'];
        if (dataField is Map) {
          return Map<String, dynamic>.from(dataField);
        }
        if (dataField is List && dataField.isNotEmpty && dataField.first is Map) {
          return Map<String, dynamic>.from(dataField.first as Map);
        }
        // If 'data' key is missing or not a Map/List, return the raw map itself
        return Map<String, dynamic>.from(rawData);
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

  Future<Map<String, dynamic>> getActivityScheduleContext([String? activityId]) async {
    final path = activityId == null
        ? '/activity/clock-in-context'
        : '/activity/$activityId/clock-out-context';
    final response = await _dio.get(path);
    return Map<String, dynamic>.from(response.data as Map);
  }

  // POST Clock-Out (End Activity)
  Future<Map<String, dynamic>> clockOut(
    String activityId, {
    String? notes,
    String? lateReason,
    String? location,
  }) async {
    try {
      final data = <String, dynamic>{
        if (lateReason != null) 'lateReason': lateReason,
      };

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
        return Map<String, dynamic>.from(rawData);
      }

      throw Exception('Unexpected response format: ${rawData.runtimeType}');
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<MultipartFile> _prepareEvidencePart(File file) async {
    if (!await file.exists()) throw Exception('File bukti tidak ditemukan.');
    final fileName = path.basename(file.path).toLowerCase();
    final isPhoto = isEvidencePhoto(fileName);
    const documentExtensions = {'.pdf', '.doc', '.docx', '.xls', '.xlsx'};
    if (!isPhoto && !documentExtensions.contains(path.extension(fileName))) {
      throw Exception(
        'Format bukti harus JPEG, PNG, PDF, DOC/DOCX, atau XLS/XLSX.',
      );
    }

    final size = await file.length();
    if (isPhoto && size > evidenceImageTargetBytes) {
      final compressed =
          await compute(compressEvidenceImage, await file.readAsBytes());
      final baseName = path.basenameWithoutExtension(fileName);
      return MultipartFile.fromBytes(
        compressed.bytes,
        filename: '$baseName${compressed.extension}',
        contentType:
            DioMediaType('image', compressed.extension == '.png' ? 'png' : 'jpeg'),
      );
    }
    if (size > AppConfig.maxFileSize) {
      throw Exception('Ukuran file maksimal 10 MB.');
    }
    return MultipartFile.fromFile(file.path, filename: fileName);
  }

  // POST Upload Evidence
  Future<Map<String, dynamic>> uploadEvidence(String activityId, File file) async {
    try {
      final evidence = await _prepareEvidencePart(file);
      final formData = FormData.fromMap({'file': evidence});
      print('DEBUG uploadEvidence: Sending ${evidence.length} bytes');

      final response = await _dio.post(
        '/activity/$activityId/upload-evidence',
        data: formData,
        // Don't set Content-Type header manually - let Dio handle it with proper boundary
      );

      print('DEBUG uploadEvidence: Response status=${response.statusCode}');
      print('DEBUG uploadEvidence: Raw response type=${response.data.runtimeType}');
      print('DEBUG uploadEvidence: Raw response data=${response.data}');

      // Normalize response: handle both List and Map responses
      final rawData = response.data;

      if (rawData is List) {
        if (rawData.isNotEmpty && rawData.first is Map) {
          print('DEBUG uploadEvidence: Normalized List response');
          return Map<String, dynamic>.from(rawData.first as Map);
        }
        throw Exception('Server returned empty list or invalid data structure');
      } else if (rawData is Map) {
        if (rawData.containsKey('data') && rawData['data'] is Map) {
          print('DEBUG uploadEvidence: Unwrapped data key');
          return Map<String, dynamic>.from(rawData['data'] as Map);
        }
        // Some backends return the updated activity directly without a 'data' wrapper
        print('DEBUG uploadEvidence: Returning Map directly (no data wrapper)');
        return Map<String, dynamic>.from(rawData);
      }

      throw Exception('Unexpected response format: ${rawData.runtimeType}');
    } on DioException catch (e) {
      // Handle 413 Payload Too Large
      if (e.response?.statusCode == 413) {
        throw Exception('File size exceeds server limit');
      }

      print('❌ DEBUG uploadEvidence: DioException occurred');
      print('   Status code: ${e.response?.statusCode}');
      print('   Message: ${e.message}');
      print('   Error type: ${e.type}');
      print('   Request URL: ${e.requestOptions.uri}');
      print('   Request method: ${e.requestOptions.method}');
      print('   Request path: ${e.requestOptions.path}');
      print('   Response body: ${e.response?.data}');
      print('   Error: ${e.error}');
      print('   Stack trace: ${e.stackTrace}');

      throw _handleError(e);
    } catch (e, stackTrace) {
      print('❌ DEBUG uploadEvidence: Unexpected exception');
      print('   Error: $e');
      print('   Stack trace: $stackTrace');
      rethrow;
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

  // GET Activity Stats/Ranking
  // Returns ranking data: { activityRank, activityTotal, productivityRank, productivityTotal }
  Future<Map<String, dynamic>> getActivityRanking({String period = 'monthly'}) async {
    try {
      print("🔵 API: Fetching ranking for period=$period");
      final response = await _dio.get('/activity/stats/ranking', queryParameters: {
        'period': period, // weekly, monthly, yearly
      });
      print("🔵 API: Raw response.data type: ${response.data.runtimeType}");
      print("🔵 API: Raw response.data: ${response.data}");
      
      final result = response.data['data'] ?? response.data;
      print("🔵 API: Normalized result: $result");
      return result;
    } on DioException catch (e) {
      print("❌ API: DioError fetching ranking: ${e.message}");
      throw _handleError(e);
    } catch (e) {
      print("❌ API: Error fetching ranking: $e");
      rethrow;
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
        return Map<String, dynamic>.from(rawData);
      }

      throw Exception('Unexpected response format: ${rawData.runtimeType}');
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // DELETE Activity
  Future<void> deleteActivity(String activityId) async {
    try {
      final response = await _dio.delete('/activity/$activityId');

      final rawData = response.data;
      // We don't necessarily need returned data, just ensure no error.
      if (rawData is Map && rawData.containsKey('data')) return;
      return;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // POST Create Activity manually
  Future<Map<String, dynamic>> createActivity({
    String? title,
    required String workPlanId,
    String? description,
    String? activityType,
    String? status,
    String? notes,
    String? location,
    String? startDate,
    String? endDate,
    String shiftType = 'REGULER',
  }) async {
    try {
      final data = <String, dynamic>{
        'shiftType': shiftType,
        'workPlanId': workPlanId,
      };
      if (title != null && title.isNotEmpty) data['title'] = title;
      if (description != null && description.isNotEmpty) data['description'] = description;
      if (activityType != null && activityType.isNotEmpty) data['activityType'] = activityType;
      if (status != null && status.isNotEmpty) data['status'] = status;
      if (notes != null && notes.isNotEmpty) data['notes'] = notes;
      if (location != null && location.isNotEmpty) data['location'] = location;
      if (startDate != null && startDate.isNotEmpty) data['startDate'] = startDate;
      if (endDate != null && endDate.isNotEmpty) data['endDate'] = endDate;

      final response = await _dio.post('/activity', data: data);

      final rawData = response.data;

      // Normalize potential List response to a Map (take first element)
      if (rawData is List) {
        if (rawData.isNotEmpty && rawData.first is Map) {
          return Map<String, dynamic>.from(rawData.first as Map);
        }
        throw Exception('Server returned empty list or invalid data structure');
      } else if (rawData is Map) {
        if (rawData.containsKey('data') && rawData['data'] is Map) {
          return Map<String, dynamic>.from(rawData['data'] as Map);
        }
        return Map<String, dynamic>.from(rawData);
      }

      throw Exception('Unexpected response format: ${rawData.runtimeType}');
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

  Future<List<Map<String, dynamic>>> getValidatorAssignees({int? limit, int? offset}) async {
    try {
      final queryParams = <String, dynamic>{};
      if (limit != null) queryParams['limit'] = limit;
      if (offset != null) queryParams['offset'] = offset;

      final response = await _dio.get('/validator/assignees', queryParameters: queryParams.isNotEmpty ? queryParams : null);

      if (response.data is Map) {
        final dataList = response.data['data'];
        if (dataList is List) {
          return List<Map<String, dynamic>>.from(dataList);
        }
      }

      if (response.data is List) {
        return List<Map<String, dynamic>>.from(response.data);
      }

      return [];
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// GET /validator/activities?limit=&offset=&status=&userId=&asnId=
  /// Returns a paginated list of activities for validation (with optional filters)
  Future<Map<String, dynamic>> getValidatorActivities({int? limit, int? offset, String? status, String? userId, String? asnId}) async {
    try {
      final queryParams = <String, dynamic>{};
      if (limit != null) queryParams['limit'] = limit;
      if (offset != null) queryParams['offset'] = offset;
      if (status != null) queryParams['status'] = status;
      if (userId != null) queryParams['userId'] = userId;
      if (asnId != null) queryParams['asnId'] = asnId;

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

  /// GET /validator/activities?limit=&offset=
  /// Returns a paginated list of activities pending verification
  Future<Map<String, dynamic>> getValidatorPendingActivities({int? limit, int? offset}) async {
    return getValidatorActivities(limit: limit, offset: offset, status: 'IN_VERIFICATION');
  }

  /// POST /validator/activities/:id/approve
  Future<Map<String, dynamic>> approveActivityValidator(String activityId, {String? reason}) async {
    try {
      // Server expects a non-empty 'reason' string. Provide a default if missing.
      final payload = <String, dynamic>{'reason': (reason != null && reason.trim().isNotEmpty) ? reason.trim() : 'Disetujui'};
      try {
        print('DEBUG approveActivityValidator: payload=$payload');
      } catch (_) {}

      final response = await _dio.post('/validator/activities/$activityId/approve', data: payload);
      return response.data['data'] ?? response.data;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// POST /validator/activities/:id/reject
  Future<Map<String, dynamic>> rejectActivityValidator(String activityId, {required String reason}) async {
    try {
      // Debug: log what we're sending
      try {
        print('DEBUG rejectActivityValidator: activityId=$activityId');
        print('DEBUG rejectActivityValidator: reason="$reason" (length=${reason.length})');
      } catch (_) {}

      // Send JSON body — backend expects { "reason": "..." }
      final payload = {'reason': reason};
      try {
        print('DEBUG rejectActivityValidator: sending JSON payload: $payload');
      } catch (_) {}

      final response = await _dio.post(
        '/validator/activities/$activityId/reject',
        data: payload,
      );

      try {
        print('DEBUG rejectActivityValidator: SUCCESS response status=${response.statusCode} body=${response.data}');
      } catch (_) {}

      return response.data['data'] ?? response.data;
    } on DioException catch (e) {
      // Print server response for diagnosis
      try {
        print('DEBUG rejectActivityValidator: FAILED status=${e.response?.statusCode}');
        print('DEBUG rejectActivityValidator: response body=${e.response?.data}');
      } catch (_) {}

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
        shiftType: data['shiftType'] ?? 'REGULER',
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
        final evidence = await _prepareEvidencePart(imageFile);
        final formData = FormData.fromMap({
          'status': 'done',
          'end_time': endTime,
          'evidence': evidence,
          '_method': 'PUT',
        });

        final response = await _dio.post('/activities/$id/finish', data: formData);
        return response.data['data'] ?? response.data;
      } on DioException catch (e) {
        throw _handleError(e);
      }
    }
  }

  // GET activities for a specific user: /validator/activities/user/:id
  Future<Map<String, dynamic>> getActivitiesByUser(String userId, {int? page, int? limit}) async {
    try {
      final queryParams = <String, dynamic>{};
      if (page != null) queryParams['page'] = page;
      if (limit != null) queryParams['limit'] = limit;

      final endpoint = '/validator/activities/user/$userId';
      final response = await _dio.get(endpoint, queryParameters: queryParams.isNotEmpty ? queryParams : null);

      // Normalize response similar to getActivities
      if (response.data is List) {
        return {'data': response.data, 'total': (response.data as List).length};
      }
      return response.data;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // GET Rejection Reason for a single activity
  Future<Map<String, dynamic>> getActivityRejectionReason(String id) async {
    try {
      print('🔵 API getActivityRejectionReason: Calling GET /activity/$id/rejection-reason');
      final response = await _dio.get('/activity/$id/rejection-reason');
      print('✅ API getActivityRejectionReason: Got response status=${response.statusCode}');
      final rawData = response.data;
      print('✅ API getActivityRejectionReason: Response data type=${rawData.runtimeType}, data=$rawData');

      if (rawData is List) {
        if (rawData.isNotEmpty && rawData.first is Map) {
          final result = Map<String, dynamic>.from(rawData.first as Map);
          print('✅ API getActivityRejectionReason: Returning first item from List: $result');
          return result;
        }
        throw Exception('Server returned empty list or invalid data structure');
      } else if (rawData is Map) {
        if (rawData.containsKey('data') && rawData['data'] is Map) {
          final result = Map<String, dynamic>.from(rawData['data'] as Map);
          print('✅ API getActivityRejectionReason: Returning data wrapper: $result');
          return result;
        }
        final result = Map<String, dynamic>.from(rawData);
        print('✅ API getActivityRejectionReason: Returning Map directly: $result');
        return result;
      }

      throw Exception('Unexpected response format: ${rawData.runtimeType}');
    } on DioException catch (e) {
      print('❌ API getActivityRejectionReason: DioException status=${e.response?.statusCode}, message=${e.message}');
      print('❌ API getActivityRejectionReason: Response body=${e.response?.data}');
      throw _handleError(e);
    } catch (e) {
      print('❌ API getActivityRejectionReason: Unexpected error: $e');
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // ERROR HELPER
  // ---------------------------------------------------------------------------
  // Normalize various server message formats into a single readable string.
  String _formatServerMessage(dynamic msg) {
    if (msg == null) return 'Terjadi kesalahan pada server.';
    if (msg is String) return msg;
    if (msg is List) {
      try {
        return msg.map((e) => e?.toString() ?? '').where((s) => s.isNotEmpty).join('; ');
      } catch (_) {
        return msg.toString();
      }
    }
    if (msg is Map) {
      // Try common keys
      if (msg.containsKey('message')) return _formatServerMessage(msg['message']);
      try {
        return msg.values.map((e) => e?.toString() ?? '').where((s) => s.isNotEmpty).join('; ');
      } catch (_) {
        return msg.toString();
      }
    }
    return msg.toString();
  }

  Exception _handleError(DioException e) {
    // ⚠️ PRINT THE REAL ERROR TO CONSOLE
    print("DEBUG ERROR: ${e.message}");
    print("DEBUG TYPE: ${e.type}");
    print("DEBUG ERROR OBJECT: ${e.error}");

    // Timeout / connectivity
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return Exception("Koneksi internet lambat/terputus.");
    }

    // If server provided a response body, try to extract a readable message
    if (e.response != null) {
      try {
        final body = e.response?.data;
        // If the body is a map and contains 'message' key, prefer it
        if (body is Map && body.containsKey('message')) {
          return Exception(_formatServerMessage(body['message']));
        }
        // Otherwise try to format the whole body
        return Exception(_formatServerMessage(body));
      } catch (_) {
        return Exception('Terjadi kesalahan pada server.');
      }
    }

    // Fallback to Dio message
    final fallback = e.message ?? "Tidak dapat terhubung ke server.";
    return Exception(fallback);
  }

  /// GET /dashboard/rankings
  /// Example:
  /// /dashboard/rankings?metric=productivity&startDate=2026-01&instansiId=...&role=Analis%20Kebijakan&limit=10&offset=0
  Future<Map<String, dynamic>> getDashboardRankings({
    required String metric,
    required String startDate,
    String? endDate,
    String? instansiId,
    String? role,
    int? limit,
    int? offset,
  }) async {
    try {
      final queryParams = <String, dynamic>{
        'metric': metric,
        'startDate': startDate,
      };
      if (endDate != null && endDate.trim().isNotEmpty) queryParams['endDate'] = endDate.trim();
      if (instansiId != null && instansiId.trim().isNotEmpty) queryParams['instansiId'] = instansiId.trim();
      if (role != null && role.trim().isNotEmpty) queryParams['role'] = role.trim();
      if (limit != null) queryParams['limit'] = limit;
      if (offset != null) queryParams['offset'] = offset;

      final response = await _dio.get('/dashboard/rankings', queryParameters: queryParams);
      final raw = response.data;

      if (raw is Map<String, dynamic>) {
        return raw;
      }
      if (raw is List) {
        return {
          'metric': metric,
          'params': {
            'startDate': startDate,
            'endDate': endDate,
            'instansiId': instansiId,
            'role': role,
          },
          'pagination': {
            'total': raw.length,
            'limit': limit ?? raw.length,
            'offset': offset ?? 0,
            'hasNext': false,
          },
          'data': List<Map<String, dynamic>>.from(raw),
        };
      }

      throw Exception('Unexpected response format: ${raw.runtimeType}');
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// GET /dashboard/rankings (Current User - returns both rankings in one call)
  /// Query: GET /dashboard/rankings?period=month
  /// Response: {
  ///   "success": true,
  ///   "period": "Month",
  ///   "startDate": "2026-4",
  ///   "data": [{
  ///     "asnId": "...",
  ///     "asnName": "Iqbal Tio",
  ///     "productivityRanking": 1,
  ///     "activityRanking": 1,
  ///     "totalAsn": 3
  ///   }]
  /// }
  Future<Map<String, dynamic>> getCurrentUserRankings({
    required String period, // 'week', 'month', 'year'
  }) async {
    try {
      print("🔵 API: Fetching current user rankings");
      print("   period: $period");

      final queryParams = <String, dynamic>{
        'period': period,
      };

      final response = await _dio.get('/dashboard/rankings', queryParameters: queryParams);
      final raw = response.data;

      print("🔵 API: Raw response: $raw");

      if (raw is Map<String, dynamic>) {
        return raw;
      }

      throw Exception('Unexpected response format: ${raw.runtimeType}');
    } on DioException catch (e) {
      print("❌ API: DioError fetching current user rankings: ${e.message}");
      throw _handleError(e);
    } catch (e) {
      print("❌ API: Error fetching current user rankings: $e");
      rethrow;
    }
  }
}
