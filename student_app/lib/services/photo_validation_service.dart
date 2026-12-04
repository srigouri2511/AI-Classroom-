import 'dart:math' as math;
import 'dart:typed_data';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import '../models/student_model.dart';
import 'temp_file_helper_stub.dart'
    if (dart.library.io) 'temp_file_helper_io.dart';

abstract class FaceDetectionProvider {
  Future<List<DetectedFaceRegion>> detectFaces({
    required Uint8List imageBytes,
    String? filePath,
  });

  Future<void> dispose();
}

class MlKitFaceDetectionProvider implements FaceDetectionProvider {
  final FaceDetector _detector = FaceDetector(
    options: FaceDetectorOptions(
      performanceMode: FaceDetectorMode.fast,
      enableClassification: false,
      minFaceSize: 0.12,
    ),
  );

  @override
  Future<List<DetectedFaceRegion>> detectFaces({
    required Uint8List imageBytes,
    String? filePath,
  }) async {
    Future<List<DetectedFaceRegion>> runOnPath(String path) async {
      final inputImage = InputImage.fromFilePath(path);
      final faces = await _detector.processImage(inputImage);
      return faces
          .map(
            (f) => DetectedFaceRegion(
              left: f.boundingBox.left,
              top: f.boundingBox.top,
              width: f.boundingBox.width,
              height: f.boundingBox.height,
            ),
          )
          .toList();
    }

    try {
      return await withTempImageFile(imageBytes, runOnPath);
    } catch (tempErr) {
      if (filePath != null && filePath.isNotEmpty) {
        return await runOnPath(filePath);
      }
      throw Exception(tempErr.toString());
    }
  }

  @override
  Future<void> dispose() => _detector.close();
}

class PhotoValidationService {
  static const int minWidth = 240;
  static const int minHeight = 240;
  static const double minBrightness = 35.0;
  static const double maxBrightness = 230.0;
  static const double minContrast = 15.0;
  static const double minSharpness = 25.0;
  static const double minFaceWidthRatio = 0.14;

  final FaceDetectionProvider _faceDetector;

  PhotoValidationService({FaceDetectionProvider? faceDetector})
      : _faceDetector = faceDetector ?? MlKitFaceDetectionProvider();

  Future<PhotoValidationResult> validateAndExtractEmbedding({
    required Uint8List imageBytes,
    String? filePath,
  }) async {
    final rawDecoded = img.decodeImage(imageBytes);
    if (rawDecoded == null) {
      return const PhotoValidationResult(
        isValid: false,
        width: 0,
        height: 0,
        brightness: 0,
        contrast: 0,
        sharpnessScore: 0,
        faceDetected: false,
        faceCount: 0,
        rejectionReasons: ['Unable to decode image file. Please retake.'],
      );
    }

    // Bake EXIF orientation and cap large camera resolutions so coordinates
    // and ML Kit input always match upright pixel space.
    var upright = img.bakeOrientation(rawDecoded);
    if (upright.width > 960 || upright.height > 960) {
      upright = upright.width >= upright.height
          ? img.copyResize(upright, width: 960)
          : img.copyResize(upright, height: 960);
    }
    final normalizedJpg = Uint8List.fromList(img.encodeJpg(upright, quality: 92));

    final reasons = <String>[];
    if (upright.width < minWidth || upright.height < minHeight) {
      reasons.add(
        'Image resolution (${upright.width}x${upright.height}) is too low (min ${minWidth}x$minHeight).',
      );
    }

    final metrics = _computeQualityMetrics(upright);
    if (metrics.brightness < minBrightness) {
      reasons.add('Photo is too dark. Move to a well-lit area.');
    } else if (metrics.brightness > maxBrightness) {
      reasons.add('Photo is overexposed. Avoid harsh direct light.');
    }
    if (metrics.contrast < minContrast) {
      reasons.add('Image contrast is too low or lens is obscured.');
    }
    if (metrics.sharpness < minSharpness) {
      reasons.add('Photo appears blurry. Hold the camera steady.');
    }

    List<DetectedFaceRegion> faces = const [];
    try {
      faces = await _faceDetector.detectFaces(
        imageBytes: normalizedJpg,
        filePath: filePath,
      );
    } catch (err) {
      reasons.add('Face detection error: $err');
      return PhotoValidationResult(
        isValid: false,
        width: upright.width,
        height: upright.height,
        brightness: metrics.brightness,
        contrast: metrics.contrast,
        sharpnessScore: metrics.sharpness,
        faceDetected: false,
        faceCount: 0,
        rejectionReasons: reasons,
      );
    }

    if (faces.isEmpty) {
      reasons.add('No face detected. Keep your face centered inside the oval.');
    } else if (faces.length > 1) {
      reasons.add(
        'Multiple faces detected (${faces.length}). Ensure only you are in the frame.',
      );
    } else {
      final face = faces.first;
      final widthRatio = face.width / upright.width;
      if (widthRatio < minFaceWidthRatio) {
        reasons.add('Face is too far away. Move closer to the camera.');
      }
    }

    List<double>? embedding;
    if (reasons.isEmpty) {
      embedding = _extractFaceEmbedding(upright, faces.first);
    }

    return PhotoValidationResult(
      isValid: reasons.isEmpty,
      width: upright.width,
      height: upright.height,
      brightness: NumberFormatHelper.round2(metrics.brightness),
      contrast: NumberFormatHelper.round2(metrics.contrast),
      sharpnessScore: NumberFormatHelper.round2(metrics.sharpness),
      faceDetected: faces.isNotEmpty,
      faceCount: faces.length,
      rejectionReasons: reasons,
      embeddingVector: embedding,
    );
  }

  _QualityMetrics _computeQualityMetrics(img.Image source) {
    final scaled = img.copyResize(source, width: 128, height: 128);
    final w = scaled.width;
    final h = scaled.height;
    final luma = List<double>.filled(w * h, 0);

    double sum = 0;
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final pixel = scaled.getPixel(x, y);
        final yVal = 0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b;
        luma[y * w + x] = yVal;
        sum += yVal;
      }
    }

    final mean = sum / luma.length;
    double varSum = 0;
    for (final v in luma) {
      final diff = v - mean;
      varSum += diff * diff;
    }
    final stdDev = math.sqrt(varSum / luma.length);

    double lapSum = 0;
    double lapSqSum = 0;
    int lapCount = 0;
    for (int y = 1; y < h - 1; y++) {
      for (int x = 1; x < w - 1; x++) {
        final center = luma[y * w + x];
        final lap = luma[(y - 1) * w + x] +
            luma[(y + 1) * w + x] +
            luma[y * w + (x - 1)] +
            luma[y * w + (x + 1)] -
            4 * center;
        lapSum += lap;
        lapSqSum += lap * lap;
        lapCount++;
      }
    }

    final lapMean = lapCount > 0 ? lapSum / lapCount : 0.0;
    final lapVar = lapCount > 0 ? (lapSqSum / lapCount) - (lapMean * lapMean) : 0.0;

    return _QualityMetrics(
      brightness: mean,
      contrast: stdDev,
      sharpness: lapVar < 0 ? 0 : lapVar,
    );
  }

  /// Generates a 128-dimensional L2-normalized spatial + gradient embedding
  /// from the detected face bounding box (64 spatial luma + 64 edge magnitude).
  List<double> _extractFaceEmbedding(img.Image source, DetectedFaceRegion face) {
    final cropX = face.left.floor().clamp(0, source.width - 2);
    final cropY = face.top.floor().clamp(0, source.height - 2);
    final cropW = face.width.ceil().clamp(2, source.width - cropX);
    final cropH = face.height.ceil().clamp(2, source.height - cropY);

    final faceCrop = img.copyCrop(
      source,
      x: cropX,
      y: cropY,
      width: cropW,
      height: cropH,
    );
    final grid = img.copyResize(faceCrop, width: 8, height: 8);

    final lumaGrid = List<double>.filled(64, 0);
    double lumaMean = 0;
    for (int y = 0; y < 8; y++) {
      for (int x = 0; x < 8; x++) {
        final p = grid.getPixel(x, y);
        final val = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
        lumaGrid[y * 8 + x] = val;
        lumaMean += val;
      }
    }
    lumaMean /= 64.0;

    final rawFeatures = <double>[];
    for (final val in lumaGrid) {
      rawFeatures.add(val - lumaMean);
    }

    for (int y = 0; y < 8; y++) {
      for (int x = 0; x < 8; x++) {
        final left = lumaGrid[y * 8 + (x > 0 ? x - 1 : x)];
        final right = lumaGrid[y * 8 + (x < 7 ? x + 1 : x)];
        final up = lumaGrid[(y > 0 ? y - 1 : y) * 8 + x];
        final down = lumaGrid[(y < 7 ? y + 1 : y) * 8 + x];
        final gx = right - left;
        final gy = down - up;
        rawFeatures.add(math.sqrt(gx * gx + gy * gy));
      }
    }

    double sumSq = 0;
    for (final v in rawFeatures) {
      sumSq += v * v;
    }
    final norm = math.sqrt(sumSq);
    if (norm == 0) {
      return List<double>.filled(rawFeatures.length, 0);
    }
    return rawFeatures
        .map((v) => double.parse((v / norm).toStringAsFixed(6)))
        .toList();
  }

  Future<void> dispose() => _faceDetector.dispose();
}

class _QualityMetrics {
  final double brightness;
  final double contrast;
  final double sharpness;

  const _QualityMetrics({
    required this.brightness,
    required this.contrast,
    required this.sharpness,
  });
}

class NumberFormatHelper {
  static double round2(double value) =>
      double.parse(value.toStringAsFixed(2));
}
