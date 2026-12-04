import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/faculty_models.dart';

class FacultyApiException implements Exception {
  final int statusCode;
  final String message;

  FacultyApiException(this.statusCode, this.message);

  @override
  String toString() => 'FacultyApiException($statusCode): $message';
}

class FacultyApiService extends ChangeNotifier {
  static const Duration _requestTimeout = Duration(seconds: 10);

  final http.Client _client;
  String? _token;
  FacultyAccount? _currentFaculty;

  FacultyApiService({http.Client? client}) : _client = client ?? http.Client();

  FacultyAccount? get currentFaculty => _currentFaculty;
  bool get isAuthenticated => _token != null && _currentFaculty != null;

  Map<String, String> _headers({bool authenticated = true}) {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (authenticated && _token != null) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  Future<http.Response> _runRequest(Future<http.Response> Function() fn) async {
    try {
      return await fn().timeout(_requestTimeout);
    } on TimeoutException {
      throw FacultyApiException(
        408,
        'Connection timed out reaching ${FacultyApiConfig.baseUrl}. Ensure phone and PC are on the same Wi-Fi and the backend is running.',
      );
    } on FacultyApiException {
      rethrow;
    } catch (err) {
      throw FacultyApiException(
        503,
        'Cannot reach ${FacultyApiConfig.baseUrl} ($err). Check Wi-Fi and backend status.',
      );
    }
  }

  Future<FacultyAccount> login({
    required String email,
    required String password,
  }) async {
    final response = await _runRequest(
      () => _client.post(
        Uri.parse('${FacultyApiConfig.baseUrl}/auth/faculty/login'),
        headers: _headers(authenticated: false),
        body: jsonEncode({
          'email': email.trim().toLowerCase(),
          'password': password,
        }),
      ),
    );
    final body = _decodeJson(response);
    _token = body['token'] as String;
    _currentFaculty =
        FacultyAccount.fromJson(body['faculty'] as Map<String, dynamic>);
    notifyListeners();
    return _currentFaculty!;
  }

  Future<FacultyAccount> registerFaculty({
    required String name,
    required String email,
    required String password,
    String? department,
  }) async {
    final response = await _runRequest(
      () => _client.post(
        Uri.parse('${FacultyApiConfig.baseUrl}/auth/faculty/register'),
        headers: _headers(authenticated: false),
        body: jsonEncode({
          'name': name.trim(),
          'email': email.trim().toLowerCase(),
          'password': password,
          'role': 'FACULTY',
          if (department != null && department.trim().isNotEmpty)
            'department': department.trim(),
        }),
      ),
    );
    final body = _decodeJson(response);
    _token = body['token'] as String;
    _currentFaculty =
        FacultyAccount.fromJson(body['faculty'] as Map<String, dynamic>);
    notifyListeners();
    return _currentFaculty!;
  }

  void logout() {
    _token = null;
    _currentFaculty = null;
    notifyListeners();
  }

  Future<List<Classroom>> fetchClasses() async {
    final facultyId = _currentFaculty?.facultyId;
    final uri = Uri.parse('${FacultyApiConfig.baseUrl}/classes').replace(
      queryParameters: facultyId != null ? {'faculty_id': facultyId} : null,
    );
    final response = await _runRequest(
      () => _client.get(uri, headers: _headers()),
    );
    final body = _decodeJson(response);
    final raw = body['classes'] as List<dynamic>? ?? const [];
    return raw
        .map((c) => Classroom.fromJson(c as Map<String, dynamic>))
        .toList();
  }

  Future<Classroom> fetchClassById(String classId) async {
    final response = await _runRequest(
      () => _client.get(
        Uri.parse('${FacultyApiConfig.baseUrl}/classes/$classId'),
        headers: _headers(),
      ),
    );
    final body = _decodeJson(response);
    return Classroom.fromJson(body['class'] as Map<String, dynamic>);
  }

  Future<List<RegisteredStudent>> fetchRegisteredStudents() async {
    final response = await _runRequest(
      () => _client.get(
        Uri.parse('${FacultyApiConfig.baseUrl}/students'),
        headers: _headers(),
      ),
    );
    final body = _decodeJson(response);
    final raw = body['students'] as List<dynamic>? ?? const [];
    return raw
        .map((s) => RegisteredStudent.fromJson(s as Map<String, dynamic>))
        .toList();
  }

  Future<Classroom> createClass({
    required String classCode,
    required String className,
    String? semester,
    List<String> studentIds = const [],
  }) async {
    final response = await _runRequest(
      () => _client.post(
        Uri.parse('${FacultyApiConfig.baseUrl}/classes'),
        headers: _headers(),
        body: jsonEncode({
          'class_code': classCode.trim().toUpperCase(),
          'class_name': className.trim(),
          if (semester != null && semester.trim().isNotEmpty)
            'semester': semester.trim(),
          'student_ids': studentIds,
        }),
      ),
    );
    final body = _decodeJson(response);
    return Classroom.fromJson(body['class'] as Map<String, dynamic>);
  }

  Future<Classroom> addStudentsToClass({
    required String classId,
    required List<String> studentIds,
  }) async {
    final response = await _runRequest(
      () => _client.post(
        Uri.parse('${FacultyApiConfig.baseUrl}/classes/$classId/students'),
        headers: _headers(),
        body: jsonEncode({'student_ids': studentIds}),
      ),
    );
    final body = _decodeJson(response);
    return Classroom.fromJson(body['class'] as Map<String, dynamic>);
  }

  Future<FaceMatchPreviewResult> matchClassroomFaces({
    required String classId,
    required List<List<double>> probeVectors,
    double? threshold,
  }) async {
    final response = await _runRequest(
      () => _client.post(
        Uri.parse('${FacultyApiConfig.baseUrl}/attendance/match-face'),
        headers: _headers(),
        body: jsonEncode({
          'class_id': classId,
          'probe_vectors': probeVectors,
          'threshold': ?threshold,
        }),
      ),
    );
    final body = _decodeJson(response);
    return FaceMatchPreviewResult.fromJson(body);
  }

  Future<List<AttendanceRecord>> generateAttendanceFromMatches({
    required String classId,
    required List<AttendancePreviewRow> previewRows,
    DateTime? attendanceDate,
  }) async {
    final presentMatches = previewRows
        .where((r) => r.isPresent)
        .map((r) => {
              'student_id': r.studentId,
              'match_percentage': r.matchPercentage,
            })
        .toList();

    final response = await _runRequest(
      () => _client.post(
        Uri.parse('${FacultyApiConfig.baseUrl}/attendance/generate'),
        headers: _headers(),
        body: jsonEncode({
          'class_id': classId,
          'matches': presentMatches,
          if (attendanceDate != null)
            'recorded_at': attendanceDate.toUtc().toIso8601String(),
        }),
      ),
    );
    final body = _decodeJson(response);
    final records = body['records'] as List<dynamic>? ?? const [];
    return records
        .map((r) => AttendanceRecord.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<List<AttendanceRecord>> fetchClassAttendance(
    String classId, {
    String? date,
  }) async {
    final uri =
        Uri.parse('${FacultyApiConfig.baseUrl}/attendance/class/$classId')
            .replace(
      queryParameters: date != null && date.isNotEmpty ? {'date': date} : null,
    );
    final response = await _runRequest(
      () => _client.get(uri, headers: _headers()),
    );
    final body = _decodeJson(response);
    final records = body['records'] as List<dynamic>? ?? const [];
    return records
        .map((r) => AttendanceRecord.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Map<String, dynamic> _decodeJson(http.Response response) {
    Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw FacultyApiException(
        response.statusCode,
        'Unexpected server response (${response.statusCode})',
      );
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }
    final error = decoded['error'] as Map<String, dynamic>?;
    throw FacultyApiException(
      response.statusCode,
      (error?['message'] as String?) ?? 'Request failed (${response.statusCode})',
    );
  }
}
