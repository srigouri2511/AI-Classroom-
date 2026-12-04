import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:faculty_attendance_app/main.dart';
import 'package:faculty_attendance_app/models/faculty_models.dart';
import 'package:faculty_attendance_app/screens/attendance_review_screen.dart';
import 'package:faculty_attendance_app/services/classroom_face_service.dart';
import 'package:faculty_attendance_app/services/faculty_api_service.dart';

class FakeClassroomFaceDetector implements ClassroomFaceDetector {
  final List<DetectedFaceBox> boxes;

  FakeClassroomFaceDetector(this.boxes);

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

Uint8List buildClassroomPhotoBytes({int width = 400, int height = 300}) {
  final image = img.Image(width: width, height: height);
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final v = ((x * 3 + y * 5) % 200) + 30;
      image.setPixelRgb(x, y, v, (v + 20) % 255, 160);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

void main() {
  group('ClassroomFaceService (Step 5 Face Extraction)', () {
    test('extracts 128-D L2-normalized vectors for multiple faces across photos',
        () async {
      final service = ClassroomFaceService(
        faceDetector: FakeClassroomFaceDetector(const [
          DetectedFaceBox(left: 20, top: 20, width: 90, height: 110),
          DetectedFaceBox(left: 200, top: 30, width: 95, height: 115),
        ]),
      );

      final photoBytes = buildClassroomPhotoBytes();
      final summary = await service.extractClassroomProbeVectors([
        UploadedGroupPhoto(
          id: 'p1',
          fileName: 'room1.jpg',
          bytes: photoBytes,
        ),
      ]);

      expect(summary.totalFacesDetected, 2);
      expect(summary.probeVectors.length, 2);
      expect(summary.probeVectors[0].length, 128);
      expect(summary.updatedPhotos.first.detectedFaceCount, 2);

      final normSq =
          summary.probeVectors[0].fold<double>(0, (acc, v) => acc + v * v);
      expect(math.sqrt(normSq), closeTo(1.0, 0.01));
    });
  });

  group('WP2 Faculty Workflow (Steps 1-7)', () {
    testWidgets('Step 1 Login -> Step 2 Class List -> Step 3 Open Class',
        (WidgetTester tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/auth/faculty/login')) {
          return http.Response(
            jsonEncode({
              'token': 'faculty.jwt.token',
              'faculty': {
                'faculty_id': 'fac-001',
                'name': 'Dr. Ananya Rao',
                'email': 'faculty@contineo.edu',
                'role': 'FACULTY',
                'department': 'CSE',
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/v1/classes') {
          return http.Response(
            jsonEncode({
              'classes': [
                {
                  'class_id': 'cls-001',
                  'class_code': 'CS501-A',
                  'class_name': 'Artificial Intelligence',
                  'faculty_id': 'fac-001',
                  'semester': 'Sem 5',
                  'student_list': [
                    {
                      'student_id': 'stu-001',
                      'name': 'Aarav Sharma',
                      'usn': '1CR21CS001',
                      'email': 'aarav@contineo.edu',
                    },
                  ],
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/v1/classes/cls-001') {
          return http.Response(
            jsonEncode({
              'class': {
                'class_id': 'cls-001',
                'class_code': 'CS501-A',
                'class_name': 'Artificial Intelligence',
                'faculty_id': 'fac-001',
                'semester': 'Sem 5',
                'student_list': [
                  {
                    'student_id': 'stu-001',
                    'name': 'Aarav Sharma',
                    'usn': '1CR21CS001',
                    'email': 'aarav@contineo.edu',
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/v1/attendance/class/cls-001') {
          return http.Response(jsonEncode({'records': []}), 200);
        }
        return http.Response('{}', 404);
      });

      final api = FacultyApiService(client: mockClient);
      await tester.pumpWidget(FacultyAttendanceApp(apiService: api));

      await tester.enterText(
          find.byType(TextFormField).at(0), 'faculty@contineo.edu');
      await tester.enterText(find.byType(TextFormField).at(1), 'Password@123');
      await tester.ensureVisible(find.text('Sign In'));
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      expect(find.text('Classes • Dr. Ananya Rao'), findsOneWidget);
      expect(find.text('Faculty Dashboard'), findsOneWidget);
      expect(
          find.text('CS501-A • Artificial Intelligence'), findsOneWidget);

      await tester.tap(find.text('CS501-A • Artificial Intelligence'));
      await tester.pumpAndSettle();

      expect(find.text('Enrolled Students (1)'), findsOneWidget);
      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(find.text('1CR21CS001 • aarav@contineo.edu'), findsOneWidget);
    });

    testWidgets(
        'Step 6 & 7 Attendance Review displays Present/Absent & saves or handles 409 duplicate',
        (WidgetTester tester) async {
      int saveAttempts = 0;
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/attendance/generate')) {
          saveAttempts++;
          if (saveAttempts == 1) {
            return http.Response(
              jsonEncode({
                'error': {
                  'code': 'CONFLICT',
                  'message':
                      'Attendance has already been saved for CS501-A on 2026-12-02',
                },
              }),
              409,
            );
          }
          return http.Response(jsonEncode({'records': []}), 201);
        }
        return http.Response('{}', 404);
      });

      final api = FacultyApiService(client: mockClient);
      const classroom = Classroom(
        classId: 'cls-001',
        classCode: 'CS501-A',
        className: 'Artificial Intelligence',
        facultyId: 'fac-001',
        studentList: [
          RegisteredStudent(
            studentId: 'stu-001',
            name: 'Aarav Sharma',
            usn: '1CR21CS001',
            email: 'aarav@contineo.edu',
          ),
          RegisteredStudent(
            studentId: 'stu-002',
            name: 'Diya Nair',
            usn: '1CR21CS002',
            email: 'diya@contineo.edu',
          ),
        ],
      );

      const preview = FaceMatchPreviewResult(
        classId: 'cls-001',
        classCode: 'CS501-A',
        className: 'Artificial Intelligence',
        threshold: 75.0,
        matchedCount: 1,
        duplicateDetectionCount: 1,
        unmatchedProbeCount: 0,
        previewRows: [
          AttendancePreviewRow(
            studentId: 'stu-001',
            name: 'Aarav Sharma',
            usn: '1CR21CS001',
            matchPercentage: 96.5,
            attendanceStatus: 'Present',
          ),
          AttendancePreviewRow(
            studentId: 'stu-002',
            name: 'Diya Nair',
            usn: '1CR21CS002',
            matchPercentage: 0.0,
            attendanceStatus: 'Absent',
          ),
        ],
      );

      await tester.pumpWidget(
        FacultyAttendanceApp(
          apiService: api,
          faceService: ClassroomFaceService(
            faceDetector: FakeClassroomFaceDetector(const []),
          ),
        ),
      );

      final ctx = tester.element(find.text('Faculty Sign In'));
      Navigator.push(
        ctx,
        MaterialPageRoute(
          builder: (_) => const AttendanceReviewScreen(
            classroom: classroom,
            photoCount: 2,
            totalFacesDetected: 2,
            matchPreview: preview,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DataTable), findsOneWidget);
      expect(find.text('Present: 1'), findsOneWidget);
      expect(find.text('Absent: 1'), findsOneWidget);
      expect(find.text('Cross-photo duplicates avoided: 1'), findsOneWidget);
      expect(find.text('1CR21CS001'), findsOneWidget);
      expect(find.text('96.5%'), findsOneWidget);
      expect(find.text('Present'), findsOneWidget);
      expect(find.text('Absent'), findsOneWidget);
      expect(find.text('Re-upload Photos'), findsOneWidget);

      // Toggle second student from Absent -> Present during faculty review
      await tester.ensureVisible(find.byType(Switch).at(1));
      await tester.tap(find.byType(Switch).at(1));
      await tester.pumpAndSettle();
      expect(find.text('Present: 2'), findsOneWidget);
      expect(find.text('Absent: 0'), findsOneWidget);

      await tester.tap(find.text('Save Attendance'));
      await tester.pumpAndSettle();
      expect(
        find.text(
            'Attendance has already been saved for CS501-A on 2026-12-02'),
        findsOneWidget,
      );
    });
  });
}
