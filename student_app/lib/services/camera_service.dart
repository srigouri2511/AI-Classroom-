import 'package:camera/camera.dart';

class CameraCaptureService {
  CameraController? _controller;
  List<CameraDescription> _cameras = const [];

  CameraController? get controller => _controller;
  bool get isInitialized => _controller?.value.isInitialized == true;

  Future<void> initializeFrontCamera() async {
    _cameras = await availableCameras();
    if (_cameras.isEmpty) {
      throw StateError('No camera hardware detected on this device.');
    }

    final selected = _cameras.firstWhere(
      (cam) => cam.lensDirection == CameraLensDirection.front,
      orElse: () => _cameras.first,
    );

    final controller = CameraController(
      selected,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    await controller.initialize();
    _controller = controller;
  }

  Future<XFile> capturePhoto() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw StateError('Camera is not initialized.');
    }
    if (controller.value.isTakingPicture) {
      throw StateError('A capture is already in progress.');
    }
    return controller.takePicture();
  }

  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }
}
