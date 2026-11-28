import 'dart:convert';
import 'dart:typed_data';

import 'package:contineo_attendance/screens/selfie_capture_screen.dart';
import 'package:contineo_attendance/services/camera_service.dart';
import 'package:contineo_attendance/services/selfie_quality.dart';
import 'package:contineo_attendance/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// A valid 1x1 PNG, so the thumbnails have something real to decode.
final _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

/// Stand-in for the phone camera, used only in these tests.
class FakeCamera implements SelfieCamera {
  FakeCamera({this.failure});

  CameraFailure? failure; // set to null to let the next initialize() succeed
  int initCalls = 0;
  int captureCalls = 0;
  bool disposed = false;

  @override
  Future<void> initialize() async {
    initCalls++;
    if (failure != null) throw CameraFailureException(failure!);
  }

  @override
  Widget buildPreview(BuildContext context) =>
      const ColoredBox(key: Key('fake-preview'), color: Colors.black);

  @override
  Future<Uint8List> capture() async {
    captureCalls++;
    return Uint8List.fromList(_tinyPng);
  }

  @override
  Future<void> release() async {}

  @override
  Future<void> dispose() async => disposed = true;
}

/// Returns the queued results one by one, then "good" forever.
class FakeChecker implements SelfieQualityChecker {
  FakeChecker([List<QualityResult> queue = const []]) : _queue = [...queue];

  final List<QualityResult> _queue;

  @override
  Future<QualityResult> check(Uint8List jpegBytes) async =>
      _queue.isEmpty ? QualityResult.good : _queue.removeAt(0);
}

void main() {
  List<Uint8List>? completed;

  setUp(() => completed = null);

  Future<void> pumpCapture(
    WidgetTester tester,
    FakeCamera camera, {
    FakeChecker? checker,
  }) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: SelfieCaptureScreen(
          camera: camera,
          qualityChecker: checker ?? FakeChecker(),
          onCompleted: (photos) => completed = photos,
        ),
      ),
    );
    await tester.pump(); // let initialize() finish
  }

  final takeSelfie = find.widgetWithText(FilledButton, 'Take selfie');
  final done = find.widgetWithText(OutlinedButton, 'Done');

  testWidgets('shows the live preview and the first instruction',
      (tester) async {
    final camera = FakeCamera();
    await pumpCapture(tester, camera);

    expect(camera.initCalls, 1);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
    expect(find.text('Selfie 1 of 3'), findsOneWidget);
    expect(find.text('Look straight at the camera'), findsOneWidget);
    expect(find.text('Done'), findsNothing); // nothing to finish yet
  });

  testWidgets('Done appears after 2 selfies and returns them', (tester) async {
    await pumpCapture(tester, FakeCamera());

    await tester.tap(takeSelfie);
    await tester.pump();
    await tester.pump();
    expect(find.text('Selfie 2 of 3'), findsOneWidget);
    expect(find.text('Done'), findsNothing);

    await tester.tap(takeSelfie);
    await tester.pump();
    await tester.pump();
    expect(find.text('Selfie 3 of 3'), findsOneWidget);
    expect(done, findsOneWidget);

    await tester.tap(done);
    await tester.pump();
    expect(completed, hasLength(2));
  });

  testWidgets('after 3 selfies capturing stops and Done is the main action',
      (tester) async {
    await pumpCapture(tester, FakeCamera());

    for (var i = 0; i < 3; i++) {
      await tester.tap(takeSelfie);
      await tester.pump();
      await tester.pump();
    }

    expect(takeSelfie, findsNothing);
    expect(find.text('All 3 selfies taken'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pump();
    expect(completed, hasLength(3));
  });

  testWidgets('a poor selfie is rejected with a reason and not counted',
      (tester) async {
    final checker = FakeChecker([
      const QualityResult([QualityIssue.tooDark]),
    ]);
    await pumpCapture(tester, FakeCamera(), checker: checker);

    await tester.tap(takeSelfie);
    await tester.pump();
    await tester.pump();

    expect(find.text(QualityIssue.tooDark.message), findsOneWidget);
    expect(find.text('Selfie 1 of 3'), findsOneWidget); // still on the first

    // Retaking clears the message and this time it is accepted.
    await tester.tap(takeSelfie);
    await tester.pump();
    await tester.pump();
    expect(find.text(QualityIssue.tooDark.message), findsNothing);
    expect(find.text('Selfie 2 of 3'), findsOneWidget);
  });

  testWidgets('a selfie can be removed and retaken', (tester) async {
    await pumpCapture(tester, FakeCamera());

    for (var i = 0; i < 2; i++) {
      await tester.tap(takeSelfie);
      await tester.pump();
      await tester.pump();
    }
    expect(find.text('Selfie 3 of 3'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove selfie 2'));
    await tester.pump();

    expect(find.text('Selfie 2 of 3'), findsOneWidget);
    expect(find.text('Done'), findsNothing);
  });

  testWidgets('a capture error shows a message and allows another try',
      (tester) async {
    final camera = _FailingOnceCamera();
    await pumpCapture(tester, camera);

    await tester.tap(takeSelfie);
    await tester.pump();
    await tester.pump();
    expect(find.text('Could not take the photo. Please try again.'),
        findsOneWidget);

    await tester.tap(takeSelfie);
    await tester.pump();
    await tester.pump();
    expect(find.text('Selfie 2 of 3'), findsOneWidget);
  });

  testWidgets('denied camera permission explains what to do and can retry',
      (tester) async {
    final camera = FakeCamera(failure: CameraFailure.permissionDenied);
    await pumpCapture(tester, camera);

    expect(find.textContaining('Camera access is needed'), findsOneWidget);
    expect(find.byKey(const Key('fake-preview')), findsNothing);

    camera.failure = null; // the user now allows it
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump();

    expect(camera.initCalls, 2);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
  });

  testWidgets('a phone without a camera gets a clear message and no retry',
      (tester) async {
    await pumpCapture(tester, FakeCamera(failure: CameraFailure.noCamera));

    expect(find.textContaining('no camera'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('an unavailable camera can be retried', (tester) async {
    await pumpCapture(tester, FakeCamera(failure: CameraFailure.unavailable));

    expect(find.textContaining('could not be started'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('the camera is released when the screen closes', (tester) async {
    final camera = FakeCamera();
    await pumpCapture(tester, camera);

    await tester.pumpWidget(const SizedBox());

    expect(camera.disposed, isTrue);
  });
}

class _FailingOnceCamera extends FakeCamera {
  bool _failed = false;

  @override
  Future<Uint8List> capture() async {
    if (!_failed) {
      _failed = true;
      throw const CameraFailureException(CameraFailure.unavailable);
    }
    return super.capture();
  }
}
