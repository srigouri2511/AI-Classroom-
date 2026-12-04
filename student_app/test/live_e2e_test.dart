import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:student_enrolment/models/student_model.dart';
import 'package:student_enrolment/services/photo_validation_service.dart';
import 'package:student_enrolment/services/student_api_service.dart';

const bool _runLiveE2E = bool.fromEnvironment('RUN_LIVE_E2E');
const String _phase = String.fromEnvironment('E2E_PHASE', defaultValue: 'all');

class FixedRegionFaceDetector implements FaceDetectionProvider {
  final DetectedFaceRegion region;
  FixedRegionFaceDetector(this.region);

  @override
  Future<List<DetectedFaceRegion>> detectFaces({
    required Uint8List imageBytes,
    String? filePath,
  }) async {
    return [region];
  }

  @override
  Future<void> dispose() async {}
}

/// Generates a deterministic high-contrast structured face pattern on a clean
/// plain background so WP1 & WP2 produce matching 128-D embeddings.
Uint8List buildStructuredFacePhoto({
  required int personSeed,
  int variant = 0,
}) {
  const width = 320;
  const height = 320;
  final image = img.Image(width: width, height: height);

  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final insideFaceBox = x >= 70 && x <= 240 && y >= 50 && y <= 250;
      if (!insideFaceBox) {
        image.setPixelRgb(x, y, 232, 236, 240);
        continue;
      }
      final isRightHalf = x >= 160;
      final isUpperHalf = y < 160;
      int lum;
      if (personSeed == 1) {
        lum = ((x ~/ 16) + (y ~/ 16)) % 2 == 0 ? 210 : 45;
        if (isUpperHalf && !isRightHalf) lum = ((x ~/ 8) % 2 == 0) ? 225 : 35;
      } else {
        lum = ((x ~/ 20) % 2 == 0) ? 215 : 40;
        if (!isUpperHalf && isRightHalf) lum = ((y ~/ 12) % 2 == 0) ? 220 : 30;
      }
      final r = (lum + variant).clamp(20, 240);
      final g = (lum + variant).clamp(20, 240);
      final b = (lum + (personSeed * 15)).clamp(20, 240);
      image.setPixelRgb(x, y, r, g, b);
    }
  }

  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

void main() {
  test(
    'Live WP1 Integration: 10-photo validation, duplicate check, save & read shared DB',
    () async {
      final api = StudentApiService();

      if (_phase == 'wp1_register' || _phase == 'all') {
        final validator = PhotoValidationService(
          faceDetector: FixedRegionFaceDetector(
            const DetectedFaceRegion(left: 70, top: 50, width: 170, height: 200),
          ),
        );

        // 0. Invalid photo rejection (dark/blank photo & small face)
        final darkPhoto = img.Image(width: 320, height: 320);
        for (int y = 0; y < 320; y++) {
          for (int x = 0; x < 320; x++) {
            darkPhoto.setPixelRgb(x, y, 5, 5, 5);
          }
        }
        final invalidDark = await validator.validateAndExtractEmbedding(
          imageBytes: Uint8List.fromList(img.encodeJpg(darkPhoto)),
        );
        expect(invalidDark.isValid, isFalse);

        final noFaceValidator = PhotoValidationService(
          faceDetector: FixedRegionFaceDetector(
            const DetectedFaceRegion(left: 0, top: 0, width: 10, height: 10),
          ),
        );
        final tooSmallFace = await noFaceValidator.validateAndExtractEmbedding(
          imageBytes: buildStructuredFacePhoto(personSeed: 1, variant: 0),
        );
        expect(tooSmallFace.isValid, isFalse);

        // 1. Validate 10 photos and collect 10 real 128-D embeddings for Student 1
        final vectors1 = <List<double>>[];
        for (int i = 0; i < 10; i++) {
          final bytes = buildStructuredFacePhoto(personSeed: 1, variant: i);
          final res = await validator.validateAndExtractEmbedding(imageBytes: bytes);
          expect(res.isValid, isTrue, reason: 'Photo $i rejected: ${res.rejectionReasons}');
          expect(res.embeddingVector, isNotNull);
          vectors1.add(res.embeddingVector!);
        }

        // 2. Duplicate check before save
        final preCheck = await api.checkDuplicate(
          usn: '1CR21CS101',
          email: 'e2e.aarav@contineo.edu',
          faceVectors: vectors1,
        );
        expect(preCheck.isDuplicate, isFalse);

        // 3. Save Student 1 to shared DB
        final s1 = await api.registerStudent(
          StudentRegistrationRequest(
            name: 'E2E Aarav Sharma',
            usn: '1CR21CS101',
            email: 'e2e.aarav@contineo.edu',
            password: 'StudentPassword!1',
            consentGranted: true,
            consentTimestamp: DateTime.now().toUtc(),
            faceVectors: vectors1,
          ),
        );
        expect(s1.usn, '1CR21CS101');
        expect(s1.registrationStatus, 'REGISTERED');
        expect(s1.hasFaceData, isTrue);

        // 4. Duplicate USN and duplicate face record must be rejected
        final dupCheck = await api.checkDuplicate(
          usn: '1CR21CS101',
          email: 'other@contineo.edu',
          faceVectors: [vectors1.first],
        );
        expect(dupCheck.isDuplicate, isTrue);
        expect(dupCheck.duplicateUsn, isTrue);
        expect(dupCheck.duplicateFace, isTrue);

        await expectLater(
          () => api.registerStudent(
            StudentRegistrationRequest(
              name: 'Duplicate Face',
              usn: '1CR21CS998',
              email: 'dupface@contineo.edu',
              password: 'StudentPassword!1',
              consentGranted: true,
              consentTimestamp: DateTime.now().toUtc(),
              faceVectors: [vectors1.first],
            ),
          ),
          throwsA(
            isA<StudentApiException>().having((e) => e.statusCode, 'status', 409),
          ),
        );

        // 5. Register Student 2 (distinct face) so WP2 marks Student 2 Absent
        final vectors2 = <List<double>>[];
        for (int i = 0; i < 10; i++) {
          final bytes = buildStructuredFacePhoto(personSeed: 2, variant: i);
          final res = await validator.validateAndExtractEmbedding(imageBytes: bytes);
          expect(res.isValid, isTrue);
          vectors2.add(res.embeddingVector!);
        }
        final s2 = await api.registerStudent(
          StudentRegistrationRequest(
            name: 'E2E Diya Nair',
            usn: '1CR21CS102',
            email: 'e2e.diya@contineo.edu',
            password: 'StudentPassword!2',
            consentGranted: true,
            consentTimestamp: DateTime.now().toUtc(),
            faceVectors: vectors2,
          ),
        );
        expect(s2.usn, '1CR21CS102');
      }

      if (_phase == 'wp1_verify' || _phase == 'all') {
        final loggedIn = await api.loginStudent(
          email: 'e2e.aarav@contineo.edu',
          password: 'StudentPassword!1',
        );
        expect(loggedIn.name, 'E2E Aarav Sharma');
        expect(loggedIn.registrationStatus, 'REGISTERED');

        final profile = await api.refreshMyProfile();
        expect(profile.usn, '1CR21CS101');

        final attendance = await api.fetchMyAttendance();
        expect(attendance.length, 1);
        expect(attendance.first['class_code'], 'CS901-E2E');
        expect(attendance.first['attendance_status'], 'Present');
        expect((attendance.first['match_percentage'] as num) >= 90, isTrue);
      }
    },
    skip: !_runLiveE2E,
  );
}
