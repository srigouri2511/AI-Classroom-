import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:faculty_attendance_app/models/faculty_models.dart';
import 'package:faculty_attendance_app/services/classroom_face_service.dart';
import 'package:faculty_attendance_app/services/faculty_api_service.dart';

const bool _runLiveE2E = bool.fromEnvironment('RUN_LIVE_E2E');

class FixedClassroomFaceDetector implements ClassroomFaceDetector {
  final List<DetectedFaceBox> boxes;
  FixedClassroomFaceDetector(this.boxes);

  @override
  Future<List<DetectedFaceBox>> detectFaces({
    required Uint8List imageBytes,
    String? filePath,
  }) async {
    return boxes;
  }

  @override
  Future<void> dispose() async {}
}

/// Builds a classroom photo containing Student 1's face region at (70, 50, 170, 200)
/// matching the exact pattern enrolled in WP1.
Uint8List buildGroupPhotoContainingStudent1() {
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
      int lum = ((x ~/ 16) + (y ~/ 16)) % 2 == 0 ? 210 : 45;
      if (isUpperHalf && !isRightHalf) lum = ((x ~/ 8) % 2 == 0) ? 225 : 35;
      final r = lum.clamp(20, 240);
      final g = lum.clamp(20, 240);
      final b = (lum + 15).clamp(20, 240);
      image.setPixelRgb(x, y, r, g, b);
    }
  }

  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

void main() {
  test(
    'Live WP2 Integration: Faculty login -> view WP1 students -> create class -> face match -> save attendance',
    () async {
      final api = FacultyApiService();

      // 1. Faculty registers securely and logs in
      await api.registerFaculty(
        name: 'Dr. E2E Faculty',
        email: 'faculty.e2e@contineo.edu',
        password: 'FacultyPassword!123',
        department: 'CSE',
      );
      api.logout();
      final loggedInFaculty = await api.login(
        email: 'faculty.e2e@contineo.edu',
        password: 'FacultyPassword!123',
      );
      expect(loggedInFaculty.email, 'faculty.e2e@contineo.edu');

      // 2. WP1-registered students are immediately visible in WP2
      final registeredStudents = await api.fetchRegisteredStudents();
      final aarav = registeredStudents.firstWhere((s) => s.usn == '1CR21CS101');
      final diya = registeredStudents.firstWhere((s) => s.usn == '1CR21CS102');
      expect(aarav.name, 'E2E Aarav Sharma');
      expect(diya.name, 'E2E Diya Nair');

      // 3. Faculty creates a class in the shared DB with WP1 students
      final createdClass = await api.createClass(
        classCode: 'CS901-E2E',
        className: 'Integrated AI Attendance',
        semester: 'Sem 6',
        studentIds: [aarav.studentId, diya.studentId],
      );
      expect(createdClass.studentList.length, 2);

      // 4. Open class from shared DB
      final openedClass = await api.fetchClassById(createdClass.classId);
      expect(openedClass.studentList.map((s) => s.usn),
          containsAll(['1CR21CS101', '1CR21CS102']));

      // 5. Extract classroom probe embeddings across 2 uploaded group photos (Aarav appears in both!)
      final faceService = ClassroomFaceService(
        faceDetector: FixedClassroomFaceDetector(const [
          DetectedFaceBox(left: 70, top: 50, width: 170, height: 200),
        ]),
      );
      final groupPhotoBytes = buildGroupPhotoContainingStudent1();
      final extraction = await faceService.extractClassroomProbeVectors([
        UploadedGroupPhoto(id: 'g1', fileName: 'front.jpg', bytes: groupPhotoBytes),
        UploadedGroupPhoto(id: 'g2', fileName: 'side.jpg', bytes: groupPhotoBytes),
      ]);
      expect(extraction.totalFacesDetected, 2);

      // 6. Match against WP1 vectors in shared DB -> Aarav Present once (deduped), Diya Absent
      final preview = await api.matchClassroomFaces(
        classId: openedClass.classId,
        probeVectors: extraction.probeVectors,
      );
      expect(preview.matchedCount, 1);
      expect(preview.duplicateDetectionCount, 1);

      final aaravPreview =
          preview.previewRows.firstWhere((r) => r.usn == '1CR21CS101');
      final diyaPreview =
          preview.previewRows.firstWhere((r) => r.usn == '1CR21CS102');
      expect(aaravPreview.isPresent, isTrue);
      expect(aaravPreview.matchPercentage >= 95, isTrue);
      expect(diyaPreview.isPresent, isFalse);

      // 7. Save attendance to shared DB & verify duplicate save prevention
      final saved = await api.generateAttendanceFromMatches(
        classId: openedClass.classId,
        previewRows: preview.previewRows,
      );
      expect(saved.length, 2);

      await expectLater(
        () => api.generateAttendanceFromMatches(
          classId: openedClass.classId,
          previewRows: preview.previewRows,
        ),
        throwsA(
          isA<FacultyApiException>().having((e) => e.statusCode, 'status', 409),
        ),
      );

      final fetched = await api.fetchClassAttendance(openedClass.classId);
      expect(fetched.length, 2);
      expect(
        fetched.firstWhere((r) => r.usn == '1CR21CS101').attendanceStatus,
        'Present',
      );
      expect(
        fetched.firstWhere((r) => r.usn == '1CR21CS102').attendanceStatus,
        'Absent',
      );
    },
    skip: !_runLiveE2E,
  );
}
