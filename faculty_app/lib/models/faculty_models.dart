import 'dart:typed_data';

class FacultyAccount {
  final String facultyId;
  final String name;
  final String email;
  final String role;
  final String? department;

  const FacultyAccount({
    required this.facultyId,
    required this.name,
    required this.email,
    required this.role,
    this.department,
  });

  factory FacultyAccount.fromJson(Map<String, dynamic> json) {
    return FacultyAccount(
      facultyId: json['faculty_id'] as String,
      name: json['name'] as String,
      email: json['email'] as String,
      role: json['role'] as String,
      department: json['department'] as String?,
    );
  }
}

class RegisteredStudent {
  final String studentId;
  final String name;
  final String usn;
  final String email;
  final bool hasFaceData;

  const RegisteredStudent({
    required this.studentId,
    required this.name,
    required this.usn,
    required this.email,
    this.hasFaceData = true,
  });

  factory RegisteredStudent.fromJson(Map<String, dynamic> json) {
    return RegisteredStudent(
      studentId: json['student_id'] as String,
      name: json['name'] as String,
      usn: json['usn'] as String,
      email: json['email'] as String,
      hasFaceData:
          json['has_face_data'] == true || ((json['face_vector_dim'] ?? 1) > 0),
    );
  }
}

class Classroom {
  final String classId;
  final String classCode;
  final String className;
  final String facultyId;
  final String? semester;
  final List<RegisteredStudent> studentList;

  const Classroom({
    required this.classId,
    required this.classCode,
    required this.className,
    required this.facultyId,
    this.semester,
    required this.studentList,
  });

  factory Classroom.fromJson(Map<String, dynamic> json) {
    final rawList = json['student_list'] as List<dynamic>? ?? const [];
    return Classroom(
      classId: json['class_id'] as String,
      classCode: json['class_code'] as String,
      className: json['class_name'] as String,
      facultyId: json['faculty_id'] as String,
      semester: json['semester'] as String?,
      studentList: rawList
          .map((item) => RegisteredStudent.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class UploadedGroupPhoto {
  final String id;
  final String fileName;
  final String? filePath;
  final Uint8List bytes;
  final int? detectedFaceCount;

  const UploadedGroupPhoto({
    required this.id,
    required this.fileName,
    this.filePath,
    required this.bytes,
    this.detectedFaceCount,
  });

  UploadedGroupPhoto copyWith({
    String? fileName,
    String? filePath,
    Uint8List? bytes,
    int? detectedFaceCount,
  }) {
    return UploadedGroupPhoto(
      id: id,
      fileName: fileName ?? this.fileName,
      filePath: filePath ?? this.filePath,
      bytes: bytes ?? this.bytes,
      detectedFaceCount: detectedFaceCount ?? this.detectedFaceCount,
    );
  }
}

class AttendancePreviewRow {
  final String studentId;
  final String name;
  final String usn;
  final double matchPercentage;
  final String attendanceStatus;

  const AttendancePreviewRow({
    required this.studentId,
    required this.name,
    required this.usn,
    required this.matchPercentage,
    required this.attendanceStatus,
  });

  bool get isPresent => attendanceStatus == 'Present';

  factory AttendancePreviewRow.fromJson(Map<String, dynamic> json) {
    return AttendancePreviewRow(
      studentId: json['student_id'] as String,
      name: (json['name'] as String?) ?? '',
      usn: json['usn'] as String,
      matchPercentage: (json['match_percentage'] as num).toDouble(),
      attendanceStatus: json['attendance_status'] as String,
    );
  }
}

class FaceMatchPreviewResult {
  final String classId;
  final String classCode;
  final String className;
  final double threshold;
  final int matchedCount;
  final int duplicateDetectionCount;
  final int unmatchedProbeCount;
  final List<AttendancePreviewRow> previewRows;

  const FaceMatchPreviewResult({
    required this.classId,
    required this.classCode,
    required this.className,
    required this.threshold,
    required this.matchedCount,
    required this.duplicateDetectionCount,
    required this.unmatchedProbeCount,
    required this.previewRows,
  });

  factory FaceMatchPreviewResult.fromJson(Map<String, dynamic> json) {
    final matched = json['matched'] as List<dynamic>? ?? const [];
    final duplicates =
        json['duplicate_detections'] as List<dynamic>? ?? const [];
    final unmatched = json['unmatched_probes'] as List<dynamic>? ?? const [];
    final preview = json['attendance_preview'] as List<dynamic>? ?? const [];

    return FaceMatchPreviewResult(
      classId: json['class_id'] as String,
      classCode: json['class_code'] as String,
      className: json['class_name'] as String,
      threshold: (json['threshold'] as num?)?.toDouble() ?? 75.0,
      matchedCount: matched.length,
      duplicateDetectionCount: duplicates.length,
      unmatchedProbeCount: unmatched.length,
      previewRows: preview
          .map((item) =>
              AttendancePreviewRow.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class AttendanceRecord {
  final String attendanceId;
  final String sessionId;
  final String classId;
  final String studentId;
  final String studentName;
  final String usn;
  final double matchPercentage;
  final String attendanceStatus;
  final String recordedAt;

  const AttendanceRecord({
    required this.attendanceId,
    required this.sessionId,
    required this.classId,
    required this.studentId,
    required this.studentName,
    required this.usn,
    required this.matchPercentage,
    required this.attendanceStatus,
    required this.recordedAt,
  });

  bool get isPresent => attendanceStatus == 'Present';

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    return AttendanceRecord(
      attendanceId: json['attendance_id'] as String,
      sessionId: json['session_id'] as String,
      classId: json['class_id'] as String,
      studentId: json['student_id'] as String,
      studentName: (json['student_name'] as String?) ?? '',
      usn: json['usn'] as String,
      matchPercentage: (json['match_percentage'] as num).toDouble(),
      attendanceStatus: json['attendance_status'] as String,
      recordedAt: json['recorded_at'] as String,
    );
  }
}
