import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/student_model.dart';

class StudentApiException implements Exception {
  final int statusCode;
  final String message;

  StudentApiException(this.statusCode, this.message);

  @override
  String toString() => 'StudentApiException($statusCode): $message';
}

class StudentApiService extends ChangeNotifier {
  static const Duration _requestTimeout = Duration(seconds: 10);

  final http.Client _client;
  String? _authToken;
  StudentProfile? _currentStudent;

  StudentApiService({http.Client? client}) : _client = client ?? http.Client();

  String? get authToken => _authToken;
  StudentProfile? get currentStudent => _currentStudent;
  bool get isAuthenticated => _authToken != null && _currentStudent != null;

  Map<String, String> _headers({bool authenticated = false}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (authenticated && _authToken != null) {
      headers['Authorization'] = 'Bearer $_authToken';
    }
    return headers;
  }

  Future<http.Response> _runRequest(Future<http.Response> Function() fn) async {
    try {
      return await fn().timeout(_requestTimeout);
    } on TimeoutException {
      throw StudentApiException(
        408,
        'Connection timed out reaching ${ApiConfig.baseUrl}. Ensure phone and PC are on the same Wi-Fi and the backend is running.',
      );
    } on StudentApiException {
      rethrow;
    } catch (err) {
      throw StudentApiException(
        503,
        'Cannot reach ${ApiConfig.baseUrl} ($err). Check Wi-Fi and backend status.',
      );
    }
  }

  Future<StudentProfile> loginStudent({
    required String email,
    required String usn,
  }) async {
    final response = await _runRequest(
      () => _client.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/student/login'),
        headers: _headers(),
        body: jsonEncode({
          'email': email.trim().toLowerCase(),
          'usn': usn.trim().toUpperCase(),
        }),
      ),
    );
    final body = _decodeJson(response);
    _authToken = body['token'] as String?;
    _currentStudent =
        StudentProfile.fromJson(body['student'] as Map<String, dynamic>);
    notifyListeners();
    return _currentStudent!;
  }

  Future<DuplicateCheckResult> checkDuplicate({
    String? usn,
    String? email,
    List<List<double>>? faceVectors,
  }) async {
    final payload = <String, dynamic>{};
    if (usn != null && usn.trim().isNotEmpty) {
      payload['usn'] = usn.trim().toUpperCase();
    }
    if (email != null && email.trim().isNotEmpty) {
      payload['email'] = email.trim().toLowerCase();
    }
    if (faceVectors != null) {
      payload['face_vectors'] = faceVectors;
    }

    final response = await _runRequest(
      () => _client.post(
        Uri.parse('${ApiConfig.baseUrl}/students/check-duplicate'),
        headers: _headers(),
        body: jsonEncode(payload),
      ),
    );
    final body = _decodeJson(response);
    return DuplicateCheckResult.fromJson(body);
  }

  Future<StudentProfile> registerStudent(
      StudentRegistrationRequest request) async {
    final response = await _runRequest(
      () => _client.post(
        Uri.parse('${ApiConfig.baseUrl}/students/register'),
        headers: _headers(),
        body: jsonEncode(request.toJson()),
      ),
    );
    final body = _decodeJson(response);
    _authToken = body['token'] as String?;
    _currentStudent =
        StudentProfile.fromJson(body['student'] as Map<String, dynamic>);
    notifyListeners();
    return _currentStudent!;
  }

  Future<StudentProfile> refreshMyProfile() async {
    final student = _currentStudent;
    if (student == null || _authToken == null) {
      throw StudentApiException(401, 'Not logged in');
    }
    final response = await _runRequest(
      () => _client.get(
        Uri.parse('${ApiConfig.baseUrl}/students/${student.studentId}'),
        headers: _headers(authenticated: true),
      ),
    );
    final body = _decodeJson(response);
    _currentStudent =
        StudentProfile.fromJson(body['student'] as Map<String, dynamic>);
    notifyListeners();
    return _currentStudent!;
  }

  Future<List<Map<String, dynamic>>> fetchMyAttendance() async {
    final student = _currentStudent;
    if (student == null || _authToken == null) {
      throw StudentApiException(401, 'Not logged in');
    }
    final response = await _runRequest(
      () => _client.get(
        Uri.parse('${ApiConfig.baseUrl}/attendance/student/${student.studentId}'),
        headers: _headers(authenticated: true),
      ),
    );
    final body = _decodeJson(response);
    final records = body['records'] as List<dynamic>? ?? const [];
    return records.cast<Map<String, dynamic>>();
  }

  void logout() {
    _authToken = null;
    _currentStudent = null;
    notifyListeners();
  }

  Map<String, dynamic> _decodeJson(http.Response response) {
    Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw StudentApiException(
        response.statusCode,
        'Unexpected server response (${response.statusCode})',
      );
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }
    final error = decoded['error'] as Map<String, dynamic>?;
    throw StudentApiException(
      response.statusCode,
      (error?['message'] as String?) ?? 'Request failed (${response.statusCode})',
    );
  }
}
