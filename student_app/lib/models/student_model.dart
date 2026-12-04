import 'dart:typed_data';

class StudentProfile {
  final String studentId;
  final String name;
  final String usn;
  final String email;
  final String registrationDate;
  final bool consentGranted;
  final String? consentTimestamp;
  final bool hasFaceData;
  final int faceVectorDim;
  final String registrationStatus;

  const StudentProfile({
    required this.studentId,
    required this.name,
    required this.usn,
    required this.email,
    required this.registrationDate,
    required this.consentGranted,
    this.consentTimestamp,
    required this.hasFaceData,
    required this.faceVectorDim,
    required this.registrationStatus,
  });

  factory StudentProfile.fromJson(Map<String, dynamic> json) {
    final dim = (json['face_vector_dim'] as num?)?.toInt() ?? 0;
    final hasFace = json['has_face_data'] == true || dim > 0;
    final consent =
        json['consent_granted'] == true || json['consent_granted'] == 1;
    return StudentProfile(
      studentId: json['student_id'] as String,
      name: json['name'] as String,
      usn: json['usn'] as String,
      email: json['email'] as String,
      registrationDate: json['registration_date'] as String,
      consentGranted: consent,
      consentTimestamp: json['consent_timestamp'] as String?,
      hasFaceData: hasFace,
      faceVectorDim: dim,
      registrationStatus: (json['registration_status'] as String?) ??
          (hasFace && consent ? 'REGISTERED' : 'PENDING'),
    );
  }
}

class DuplicateCheckResult {
  final bool isDuplicate;
  final bool duplicateUsn;
  final bool duplicateEmail;
  final bool duplicateFace;
  final double? faceMatchPercentage;
  final List<String> reasons;

  const DuplicateCheckResult({
    required this.isDuplicate,
    required this.duplicateUsn,
    required this.duplicateEmail,
    required this.duplicateFace,
    this.faceMatchPercentage,
    required this.reasons,
  });

  factory DuplicateCheckResult.fromJson(Map<String, dynamic> json) {
    final rawReasons = json['reasons'] as List<dynamic>? ?? const [];
    return DuplicateCheckResult(
      isDuplicate: json['is_duplicate'] == true,
      duplicateUsn: json['duplicate_usn'] == true,
      duplicateEmail: json['duplicate_email'] == true,
      duplicateFace: json['duplicate_face'] == true,
      faceMatchPercentage: (json['face_match_percentage'] as num?)?.toDouble(),
      reasons: rawReasons.map((e) => e.toString()).toList(),
    );
  }
}

class StudentRegistrationRequest {
  final String name;
  final String usn;
  final String email;
  final String password;
  final bool consentGranted;
  final DateTime consentTimestamp;
  final List<List<double>> faceVectors;

  const StudentRegistrationRequest({
    required this.name,
    required this.usn,
    required this.email,
    required this.password,
    required this.consentGranted,
    required this.consentTimestamp,
    required this.faceVectors,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name.trim(),
      'usn': usn.trim().toUpperCase(),
      'email': email.trim().toLowerCase(),
      'password': password,
      'consent_granted': consentGranted,
      'consent_timestamp': consentTimestamp.toIso8601String(),
      'face_vectors': faceVectors,
    };
  }
}

class DetectedFaceRegion {
  final double left;
  final double top;
  final double width;
  final double height;
  final double? leftEyeOpenProbability;
  final double? rightEyeOpenProbability;
  final double? headEulerAngleY;
  final bool landmarksChecked;
  final bool hasEyeLandmarks;
  final bool hasMouthAndNoseLandmarks;
  final double? leftEyeX;
  final double? leftEyeY;
  final double? rightEyeX;
  final double? rightEyeY;

  const DetectedFaceRegion({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.leftEyeOpenProbability,
    this.rightEyeOpenProbability,
    this.headEulerAngleY,
    this.landmarksChecked = false,
    this.hasEyeLandmarks = true,
    this.hasMouthAndNoseLandmarks = true,
    this.leftEyeX,
    this.leftEyeY,
    this.rightEyeX,
    this.rightEyeY,
  });
}

class PhotoValidationResult {
  final bool isValid;
  final int width;
  final int height;
  final double brightness;
  final double contrast;
  final double sharpnessScore;
  final bool faceDetected;
  final int faceCount;
  final List<String> rejectionReasons;
  final List<double>? embeddingVector;

  const PhotoValidationResult({
    required this.isValid,
    required this.width,
    required this.height,
    required this.brightness,
    required this.contrast,
    required this.sharpnessScore,
    required this.faceDetected,
    required this.faceCount,
    required this.rejectionReasons,
    this.embeddingVector,
  });
}

class CapturedPhotoSlot {
  final int index;
  final String poseInstruction;
  final Uint8List? imageBytes;
  final String? filePath;
  final PhotoValidationResult? validation;

  const CapturedPhotoSlot({
    required this.index,
    required this.poseInstruction,
    this.imageBytes,
    this.filePath,
    this.validation,
  });

  bool get isCaptured => imageBytes != null;
  bool get isValidated => validation?.isValid == true;
  bool get isRejected => validation != null && !validation!.isValid;
}
