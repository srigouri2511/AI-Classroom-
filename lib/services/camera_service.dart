import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

/// Why the camera could not be used.
enum CameraFailure {
  /// The user refused (or has blocked) camera access.
  permissionDenied,

  /// The device has no camera.
  noCamera,

  /// Anything else: camera busy, hardware error, and so on.
  unavailable,

  /// The start-up was cancelled because the camera was released meanwhile.
  /// Not an error; callers should simply ignore it.
  cancelled,
}

class CameraFailureException implements Exception {
  const CameraFailureException(this.failure);

  final CameraFailure failure;

  @override
  String toString() => 'CameraFailureException($failure)';
}

/// What the selfie screen needs from a camera.
///
/// The screen only talks to this interface, so it can be tested without a
/// real camera (see test/selfie_capture_screen_test.dart).
abstract class SelfieCamera {
  /// Asks for camera permission (first time only) and starts the front camera.
  ///
  /// Throws [CameraFailureException] when that is not possible. Can be called
  /// again after [release] or after a failure.
  Future<void> initialize();

  /// Live preview. Only valid after [initialize] has succeeded.
  Widget buildPreview(BuildContext context);

  /// Takes one picture and returns it as JPEG bytes.
  ///
  /// The temporary file the camera plugin writes is deleted straight away, so
  /// no selfie is left on the phone (briefing: "Selfies deleted after
  /// enrolment").
  Future<Uint8List> capture();

  /// Frees the camera hardware but allows [initialize] to be called again
  /// (used when the app goes to the background).
  Future<void> release();

  /// Final clean-up. The camera cannot be used afterwards.
  Future<void> dispose();
}

/// The real camera, built on the `camera` plugin (BSD-3 licence).
class DeviceSelfieCamera implements SelfieCamera {
  CameraController? _controller;
  int _generation = 0;
  bool _disposed = false;

  @override
  Future<void> initialize() async {
    if (_disposed) throw const CameraFailureException(CameraFailure.cancelled);

    final generation = ++_generation;
    await _closeController();

    final List<CameraDescription> cameras;
    try {
      cameras = await availableCameras();
    } on CameraException {
      throw const CameraFailureException(CameraFailure.unavailable);
    }
    if (cameras.isEmpty) {
      throw const CameraFailureException(CameraFailure.noCamera);
    }

    // Selfies: prefer the front camera, fall back to whatever exists.
    final description = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    final controller = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: false, // no microphone needed, so never asked for
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      // This is where the system shows the "Allow camera?" dialog.
      await controller.initialize();
    } on CameraException catch (e) {
      await controller.dispose();
      final code = e.code.toLowerCase();
      if (code.startsWith('cameraaccess') || code.contains('permission')) {
        throw const CameraFailureException(CameraFailure.permissionDenied);
      }
      throw const CameraFailureException(CameraFailure.unavailable);
    }

    if (_disposed || generation != _generation) {
      // release() or dispose() was called while we were starting.
      await controller.dispose();
      throw const CameraFailureException(CameraFailure.cancelled);
    }
    _controller = controller;
  }

  @override
  Widget buildPreview(BuildContext context) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }
    // previewSize is reported in landscape; swap it when the phone is upright.
    final size = controller.value.previewSize!;
    final portrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: portrait ? size.height : size.width,
          height: portrait ? size.width : size.height,
          child: CameraPreview(controller),
        ),
      ),
    );
  }

  @override
  Future<Uint8List> capture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw const CameraFailureException(CameraFailure.unavailable);
    }
    final XFile file;
    try {
      file = await controller.takePicture();
    } on CameraException {
      throw const CameraFailureException(CameraFailure.unavailable);
    }
    try {
      return await file.readAsBytes();
    } finally {
      try {
        await File(file.path).delete();
      } catch (_) {
        // Already gone, or the cache is cleaned by the OS anyway.
      }
    }
  }

  @override
  Future<void> release() async {
    _generation++; // cancels a start-up that is still in progress
    await _closeController();
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await release();
  }

  Future<void> _closeController() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }
}
