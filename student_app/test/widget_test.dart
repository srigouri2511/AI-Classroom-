import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_enrolment/app.dart';
import 'package:student_enrolment/models/student_model.dart';
import 'package:student_enrolment/routes/router.dart';
import 'package:student_enrolment/services/photo_validation_service.dart';
import 'package:student_enrolment/services/registration_draft_provider.dart';
import 'package:student_enrolment/services/student_api_service.dart';

class FakeFaceDetector implements FaceDetectionProvider {
  final List<DetectedFaceRegion> facesToReturn;
  FakeFaceDetector(this.facesToReturn);

  @override
  Future<List<DetectedFaceRegion>> detectFaces({
    required Uint8List imageBytes,
    String? filePath,
  }) async {
    return facesToReturn;
  }

  @override
  Future<void> dispose() async {}
}

Uint8List buildSyntheticImageBytes({
  int width = 320,
  int height = 320,
  bool flatDark = false,
  bool clutteredBackground = false,
}) {
  final image = img.Image(width: width, height: height);
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      if (flatDark) {
        image.setPixelRgb(x, y, 5, 5, 5);
        continue;
      }
      final insideFaceBox = x >= 70 && x <= 240 && y >= 50 && y <= 250;
      if (insideFaceBox || clutteredBackground) {
        final checker = ((x ~/ 8) + (y ~/ 8)) % 2 == 0 ? 195 : 65;
        final grad = ((x * 40) ~/ width);
        image.setPixelRgb(x, y, checker, grad + 85, 140);
      } else {
        // Plain, clean light wall background
        image.setPixelRgb(x, y, 232, 236, 240);
      }
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 92));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('PhotoValidationService (Step 4 Strict Rules & Embeddings)', () {
    test('rejects dark/low-contrast images', () async {
      final service = PhotoValidationService(
        faceDetector: FakeFaceDetector(const [
          DetectedFaceRegion(left: 70, top: 50, width: 170, height: 200),
        ]),
      );
      final darkBytes = buildSyntheticImageBytes(flatDark: true);
      final result = await service.validateAndExtractEmbedding(
        imageBytes: darkBytes,
      );

      expect(result.isValid, isFalse);
      expect(result.rejectionReasons, isNotEmpty);
      expect(result.embeddingVector, isNull);
    });

    test('rejects images with no visible face', () async {
      final service = PhotoValidationService(
        faceDetector: FakeFaceDetector(const []),
      );
      final validBytes = buildSyntheticImageBytes();
      final result = await service.validateAndExtractEmbedding(
        imageBytes: validBytes,
      );

      expect(result.isValid, isFalse);
      expect(result.faceDetected, isFalse);
      expect(result.rejectionReasons.join(' '), contains('No face detected'));
    });

    test('rejects off-center, closed-eye liveness fail, mask, and busy background',
        () async {
      final validBytes = buildSyntheticImageBytes();

      // Off-center
      final offCenter = await PhotoValidationService(
        faceDetector: FakeFaceDetector(const [
          DetectedFaceRegion(left: 5, top: 5, width: 90, height: 110),
        ]),
      ).validateAndExtractEmbedding(imageBytes: validBytes);
      expect(offCenter.isValid, isFalse);
      expect(offCenter.rejectionReasons.join(' '), contains('off-center'));

      // Closed eyes (liveness fail)
      final closedEyes = await PhotoValidationService(
        faceDetector: FakeFaceDetector(const [
          DetectedFaceRegion(
            left: 70,
            top: 50,
            width: 170,
            height: 200,
            leftEyeOpenProbability: 0.05,
            rightEyeOpenProbability: 0.9,
          ),
        ]),
      ).validateAndExtractEmbedding(imageBytes: validBytes);
      expect(closedEyes.isValid, isFalse);
      expect(closedEyes.rejectionReasons.join(' '), contains('eyes'));

      // Mask / covered mouth-nose landmarks
      final masked = await PhotoValidationService(
        faceDetector: FakeFaceDetector(const [
          DetectedFaceRegion(
            left: 70,
            top: 50,
            width: 170,
            height: 200,
            landmarksChecked: true,
            hasMouthAndNoseLandmarks: false,
          ),
        ]),
      ).validateAndExtractEmbedding(imageBytes: validBytes);
      expect(masked.isValid, isFalse);
      expect(masked.rejectionReasons.join(' '), contains('mask'));

      // Cluttered background
      final clutteredBytes = buildSyntheticImageBytes(clutteredBackground: true);
      final busyBg = await PhotoValidationService(
        faceDetector: FakeFaceDetector(const [
          DetectedFaceRegion(left: 70, top: 50, width: 170, height: 200),
        ]),
      ).validateAndExtractEmbedding(imageBytes: clutteredBytes);
      expect(busyBg.isValid, isFalse);
      expect(busyBg.rejectionReasons.join(' '), contains('Background'));
    });

    test('accepts clear single-face photo and generates L2-normalized 128-D vector',
        () async {
      final service = PhotoValidationService(
        faceDetector: FakeFaceDetector(const [
          DetectedFaceRegion(
            left: 70,
            top: 50,
            width: 170,
            height: 200,
            leftEyeOpenProbability: 0.95,
            rightEyeOpenProbability: 0.94,
            landmarksChecked: true,
            hasMouthAndNoseLandmarks: true,
          ),
        ]),
      );
      final validBytes = buildSyntheticImageBytes();
      final result = await service.validateAndExtractEmbedding(
        imageBytes: validBytes,
      );

      expect(result.isValid, isTrue);
      expect(result.faceDetected, isTrue);
      expect(result.faceCount, 1);
      expect(result.embeddingVector, isNotNull);
      expect(result.embeddingVector!.length, 128);

      final normSq = result.embeddingVector!
          .fold<double>(0, (acc, v) => acc + v * v);
      expect(math.sqrt(normSq), closeTo(1.0, 0.01));
    });
  });

  group('RegistrationDraftProvider (10-Photo Progress & Consistency)', () {
    test('tracks 10 validated photos, retake clearing, and self-consistency', () {
      final draft = RegistrationDraftProvider();
      draft.setStudentDetails(
        name: 'Aarav Sharma',
        usn: '1CR21CS001',
        email: 'aarav@contineo.edu',
        password: 'Password@123',
        consentGranted: true,
      );

      final validResult = PhotoValidationResult(
        isValid: true,
        width: 320,
        height: 320,
        brightness: 120,
        contrast: 45,
        sharpnessScore: 120,
        faceDetected: true,
        faceCount: 1,
        rejectionReasons: const [],
        embeddingVector: List<double>.filled(128, 0.088),
      );

      for (int i = 0; i < 10; i++) {
        draft.updatePhotoSlot(
          index: i,
          imageBytes: Uint8List.fromList([1, 2, 3]),
          validation: validResult,
        );
      }

      expect(draft.validatedCount, 10);
      expect(draft.allPhotosMatchEachOther, isTrue);
      expect(draft.isReadyToSubmit, isTrue);

      draft.clearPhotoSlot(3);
      expect(draft.validatedCount, 9);
      expect(draft.isReadyToSubmit, isFalse);
      expect(draft.nextPendingSlotIndex(), 3);
    });
  });

  group('WP1 End-to-End UI Workflow', () {
    testWidgets('Step 1 Email+Password Login -> Step 7 View My Data',
        (WidgetTester tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/auth/student/login')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['email'], 'aarav@contineo.edu');
          expect(body['password'], 'Password@123');
          return http.Response(
            jsonEncode({
              'token': 'mock.jwt.token',
              'student': {
                'student_id': 'stu-001',
                'name': 'Aarav Sharma',
                'usn': '1CR21CS001',
                'email': 'aarav@contineo.edu',
                'registration_date': '2026-12-02T10:00:00.000Z',
                'consent_granted': true,
                'face_vector_dim': 128,
                'has_face_data': true,
                'registration_status': 'REGISTERED',
              },
            }),
            200,
          );
        }
        if (request.url.path.contains('/attendance/student/')) {
          return http.Response(jsonEncode({'records': []}), 200);
        }
        return http.Response(jsonEncode({'error': {'message': 'Not found'}}), 404);
      });

      final apiService = StudentApiService(client: mockClient);

      await tester.pumpWidget(StudentEnrolmentApp(apiService: apiService));
      expect(find.text('Existing Student Login'), findsOneWidget);
      expect(find.text('Register as New Student'), findsOneWidget);

      await tester.enterText(
          find.byType(TextFormField).at(0), 'aarav@contineo.edu');
      await tester.enterText(find.byType(TextFormField).at(1), 'Password@123');
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      expect(find.text('My Registration Data'), findsOneWidget);
      expect(find.text('Aarav Sharma'), findsNWidgets(2));
      expect(find.text('1CR21CS001'), findsOneWidget);
      expect(find.text('aarav@contineo.edu'), findsOneWidget);
      expect(find.text('REGISTERED'), findsNWidgets(2));
    });

    testWidgets(
        'Step 2 Registration collects Name/USN/Email/Password & blocks without consent',
        (WidgetTester tester) async {
      final apiService = StudentApiService(
        client: MockClient((_) async => http.Response('{}', 404)),
      );

      await tester.pumpWidget(StudentEnrolmentApp(apiService: apiService));
      await tester.ensureVisible(find.text('Register as New Student'));
      await tester.tap(find.text('Register as New Student'));
      await tester.pumpAndSettle();

      expect(find.text('Step 2: Student Registration'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), 'Diya Nair');
      await tester.enterText(find.byType(TextFormField).at(1), '1CR21CS999');
      await tester.enterText(
          find.byType(TextFormField).at(2), 'diya@contineo.edu');
      await tester.enterText(find.byType(TextFormField).at(3), 'Password@123');

      await tester.ensureVisible(find.text('Continue to 10-Photo Capture'));
      await tester.tap(find.text('Continue to 10-Photo Capture'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Explicit facial data consent is required'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue to 10-Photo Capture'));
      await tester.tap(find.text('Continue to 10-Photo Capture'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Step 3 & 4: Photos (0/10)'), findsOneWidget);
    });

    testWidgets(
        'Step 5 & 6 Duplicate Check & Save Student stores record and opens Step 7',
        (WidgetTester tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/students/check-duplicate')) {
          return http.Response(
            jsonEncode({
              'is_duplicate': false,
              'duplicate_usn': false,
              'duplicate_email': false,
              'duplicate_face': false,
              'reasons': [],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/students/register')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect((body['face_vectors'] as List).length, 10);
          expect(body['password'], 'Password@123');
          return http.Response(
            jsonEncode({
              'token': 'student.jwt.token',
              'student': {
                'student_id': 'stu-010',
                'name': body['name'],
                'usn': body['usn'],
                'email': body['email'],
                'registration_date': '2026-12-02T11:00:00.000Z',
                'consent_granted': true,
                'face_vector_dim': 128,
                'has_face_data': true,
                'registration_status': 'REGISTERED',
              },
            }),
            201,
          );
        }
        if (request.url.path.contains('/attendance/student/')) {
          return http.Response(jsonEncode({'records': []}), 200);
        }
        return http.Response('{}', 404);
      });
      final apiService = StudentApiService(client: mockClient);

      final validBytes = buildSyntheticImageBytes();
      final validator = PhotoValidationService(
        faceDetector: FakeFaceDetector(const [
          DetectedFaceRegion(left: 70, top: 50, width: 170, height: 200),
        ]),
      );
      final validation = await validator.validateAndExtractEmbedding(
        imageBytes: validBytes,
      );
      expect(validation.isValid, isTrue);

      await tester.pumpWidget(
        StudentEnrolmentApp(
          apiService: apiService,
          photoValidationService: validator,
        ),
      );

      final ctx = tester.element(find.text('Existing Student Login'));
      final draft = Provider.of<RegistrationDraftProvider>(ctx, listen: false);
      draft.setStudentDetails(
        name: 'Rohan Verma',
        usn: '1CR21CS003',
        email: 'rohan@contineo.edu',
        password: 'Password@123',
        consentGranted: true,
      );
      for (int i = 0; i < 10; i++) {
        draft.updatePhotoSlot(
          index: i,
          imageBytes: validBytes,
          validation: validation,
        );
      }

      Navigator.pushNamed(ctx, Routes.reviewSubmit);
      await tester.pumpAndSettle();

      expect(find.text('Step 5 & 6: Verify & Save'), findsOneWidget);
      expect(find.text('10 / 10'), findsOneWidget);

      await tester.ensureVisible(
          find.text('Run Duplicate Check & Save Student'));
      await tester.tap(find.text('Run Duplicate Check & Save Student'));
      await tester.pumpAndSettle();

      expect(find.text('My Registration Data'), findsOneWidget);
      expect(find.text('Rohan Verma'), findsNWidgets(2));
      expect(find.text('1CR21CS003'), findsOneWidget);
      expect(find.text('rohan@contineo.edu'), findsOneWidget);
      expect(find.text('REGISTERED'), findsNWidgets(2));
    });
  });
}
