import 'package:dio/dio.dart';
import 'package:hive/hive.dart';
import 'dart:io';
import 'package:flutter/foundation.dart' show debugPrint;

class BackendApiService {
  // Use compile-time override if provided: --dart-define=API_BASE_URL=...
  static const String _baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://medi-backend-0x9c.onrender.com',
  );
  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: _baseUrl,
      contentType: Headers.jsonContentType,
      headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer testtoken',
      },
    ),
  );

  String get baseUrl => _baseUrl;

  Map<String, String> _authHeaders() {
    try {
      if (Hive.isBoxOpen('app_settings')) {
        final box = Hive.box('app_settings');
        final token = box.get('api_token') as String?;
        if (token != null && token.isNotEmpty) {
          return {
            'Authorization': 'Bearer $token',
            'Cache-Control': 'no-cache',
          };
        }
      }
    } catch (_) {}
    return {};
  }

  // 1. Start Recording Session (POST /v1/upload-session)
  Future<String> startSession({
    required String patientId,
    required String patientName,
    required String templateId,
    required String userId,
    // Note: status and startTime should be set by the client for compliance
    // with the request schema, even if the server overrides them.
    required String status,
    required String startTimeISO8601,
  }) async {
    final Map<String, dynamic> requestBody = {
      "patientId": patientId,
      "userId": userId,
      "patientName": patientName,
      "status": status, // Sending the required status field
      "startTime": startTimeISO8601, // Sending the required timestamp
      "templateId": templateId,
    };
    debugPrint('API: POST /v1/upload-session body=$requestBody');
    final response = await _dio.post(
      '/v1/upload-session',
      data: requestBody,
      options: Options(headers: _authHeaders()),
    );
    debugPrint('API: upload-session response=${response.data}');
    final data = response.data;
    if (data is Map<String, dynamic>) {
      final v = data['id'] ?? data['sessionId'] ?? data['session'];
      if (v is String && v.isNotEmpty) return v;
      if (v != null) return v.toString();
      final nested = data['data'];
      if (nested is Map && nested['id'] is String) {
        return nested['id'] as String;
      }
    }
    if (data is String && data.isNotEmpty) return data;
    throw Exception('Invalid upload-session response');
  }

  Future<Map<String, String>> getPresignedUrlData(
    String sessionId,
    int chunkNumber,
  ) async {
    final Map<String, dynamic> requestBody = {
      "sessionId": sessionId,
      "chunkNumber": chunkNumber,
      "mimeType": "audio/wav",
    };
    debugPrint('API: POST /v1/get-presigned-url body=$requestBody');
    final response = await _dio.post(
      '/v1/get-presigned-url',
      data: requestBody,
      options: Options(headers: _authHeaders()),
    );
    debugPrint('API: presigned response=${response.data}');
    // Response schema: {"url": "...", "gcsPath": "...", "publicUrl": "..."}
    return {
      'url': response.data['url'] as String,
      'gcsPath': response.data['gcsPath'] as String,
      'publicUrl': response.data['publicUrl'] as String,
    };
  }

  // 3. Upload Audio Chunk (PUT {presignedUrl} - Direct Cloud Storage)
  // This uses the full URL returned by the previous call.
  // The documentation requires a Content-Type header.
  Future<void> uploadChunk(String url, String filePath) async {
    final file = File(filePath);
    debugPrint('API: PUT upload chunk filePath=$filePath url=$url');

    // Use MultipartFile for better compatibility
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        filePath,
        filename: file.uri.pathSegments.last,
        contentType: DioMediaType('audio', 'wav'),
      ),
    });

    try {
      await _dio.put(
        url,
        data: formData,
        options: Options(headers: {'Content-Type': 'multipart/form-data'}),
      );
      debugPrint('API: PUT upload completed filePath=$filePath');
    } catch (e) {
      debugPrint('API: PUT upload failed, trying raw bytes method');
      // Fallback: try raw bytes method
      final bytes = await file.readAsBytes();
      await _dio.put(
        url,
        data: bytes,
        options: Options(
          headers: {
            Headers.contentLengthHeader: bytes.length,
            'Content-Type': 'audio/wav',
          },
        ),
      );
      debugPrint('API: PUT upload completed (bytes method) filePath=$filePath');
    }
  }

  // 4. Confirm Chunk Received (POST /v1/notify-chunk-uploaded)
  Future<void> notifyChunkUploaded({
    required String sessionId,
    required String gcsPath,
    required int chunkNumber,
    bool isLast = false,
    int totalChunksClient = 0,
    required String publicUrl,
    required String selectedTemplateId,
  }) async {
    final Map<String, dynamic> requestBody = {
      "sessionId": sessionId,
      "gcsPath": gcsPath,
      "chunkNumber": chunkNumber,
      "isLast": isLast,
      "totalChunksClient": totalChunksClient,
      "publicUrl": publicUrl,
      "mimeType": "audio/wav",
      "selectedTemplate": "New Patient Visit",
      "selectedTemplateId": selectedTemplateId,
      "model": "fast",
    };
    debugPrint('API: POST /v1/notify-chunk-uploaded body=$requestBody');
    await _dio.post(
      '/v1/notify-chunk-uploaded',
      data: requestBody,
      options: Options(headers: _authHeaders()),
    );
    debugPrint('API: notify-chunk-uploaded done');
  }

  // --- Patient Management ---

  Future<List<dynamic>> getPatients({required String userId}) async {
    final response = await _dio.get(
      '/v1/patients',
      queryParameters: {'userId': userId},
      options: Options(headers: _authHeaders()),
    );
    final data = response.data;
    if (data is List) return data;
    if (data is Map && data['patients'] is List) {
      return data['patients'] as List<dynamic>;
    }
    return const [];
  }

  Future<Map<String, dynamic>> addPatientExt({
    required String name,
    required String userId,
  }) async {
    final response = await _dio.post(
      '/v1/add-patient-ext',
      data: {'name': name, 'userId': userId},
      options: Options(headers: _authHeaders()),
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return data;
    return {'id': data?.toString(), 'name': name, 'userId': userId};
  }

  Future<List<dynamic>> fetchSessionsByPatient(String patientId) async {
    final response = await _dio.get(
      '/v1/fetch-session-by-patient/$patientId',
      options: Options(headers: _authHeaders()),
    );
    final data = response.data;
    if (data is List) return data;
    if (data is Map && data['sessions'] is List) {
      return data['sessions'] as List<dynamic>;
    }
    return const [];
  }

  Future<void> deletePatient({required String patientId}) async {
    await _dio.delete(
      '/v1/patients/$patientId',
      options: Options(headers: _authHeaders()),
    );
  }
}
