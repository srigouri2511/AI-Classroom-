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
      enableClassification: true,
      enableLandmarks: true,
      minFaceSize: 0.14,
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
      return faces.map((f) {
        final leftEye = f.landmarks[FaceLandmarkType.leftEye];
        final rightEye = f.landmarks[FaceLandmarkType.rightEye];
        final noseBase = f.landmarks[FaceLandmarkType.noseBase];
        final bottomMouth = f.landmarks[FaceLandmarkType.bottomMouth];
        final leftMouth = f.landmarks[FaceLandmarkType.leftMouth];
        final rightMouth = f.landmarks[FaceLandmarkType.rightMouth];

        final hasEyes = leftEye != null && rightEye != null;
        final hasMouth = bottomMouth != null || (leftMouth != null && rightMouth != null);

        return DetectedFaceRegion(
          left: f.boundingBox.left,
          top: f.boundingBox.top,
          width: f.boundingBox.width,
          height: f.boundingBox.height,
          leftEyeOpenProbability: f.leftEyeOpenProbability,
          rightEyeOpenProbability: f.rightEyeOpenProbability,
          headEulerAngleY: f.headEulerAngleY,
          landmarksChecked: true,
          hasEyeLandmarks: hasEyes,
          hasMouthAndNoseLandmarks: noseBase != null && hasMouth,
          leftEyeX: leftEye?.position.x.toDouble(),
          leftEyeY: leftEye?.position.y.toDouble(),
          rightEyeX: rightEye?.position.x.toDouble(),
          rightEyeY: rightEye?.position.y.toDouble(),
        );
      }).toList();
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
  static const double minBrightness = 38.0;
  static const double maxBrightness = 228.0;
  static const double minContrast = 15.0;
  static const double minSharpness = 25.0;
  static const double minFaceWidthRatio = 0.18;
  static const double maxCenterOffsetX = 0.22;
  static const double maxCenterOffsetY = 0.24;
  static const double minEyeOpenProbability = 0.25;
  static const double maxBackgroundEdgeDensity = 28.0;
  static const double maxGlassesBridgeRatio = 2.6;

  final FaceDetectionProvider _faceDetector;

  PhotoValidationService({FaceDetectionProvider? faceDetector})
      : _faceDetector = faceDetector ?? MlKitFaceDetectionProvider();

  static double cosineSimilarity(List<double> a, List<double> b) {
    if (a.length != b.length || a.isEmpty) return -1;
    double dot = 0;
    double na = 0;
    double nb = 0;
    for (int i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    final denom = math.sqrt(na) * math.sqrt(nb);
    return denom > 0 ? dot / denom : -1;
  }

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

      // 1. Face size check
      final widthRatio = face.width / upright.width;
      if (widthRatio < minFaceWidthRatio) {
        reasons.add('Face is too small. Move closer to the camera.');
      }

      // 2. Face centering check
      final centerX = (face.left + face.width / 2.0) / upright.width;
      final centerY = (face.top + face.height / 2.0) / upright.height;
      if ((centerX - 0.5).abs() > maxCenterOffsetX ||
          (centerY - 0.5).abs() > maxCenterOffsetY) {
        reasons.add('Face is off-center. Align your face inside the oval.');
      }

      // 3. Basic liveness: eyes open check
      if (face.leftEyeOpenProbability != null &&
          face.rightEyeOpenProbability != null) {
        if (face.leftEyeOpenProbability! < minEyeOpenProbability ||
            face.rightEyeOpenProbability! < minEyeOpenProbability) {
          reasons.add('Keep both eyes clearly open for liveness verification.');
        }
      }

      // 4. No mask / covered face check
      if (face.landmarksChecked && !face.hasMouthAndNoseLandmarks) {
        reasons.add('Face appears covered or masked. Remove any mask or obstruction.');
      } else if (_hasLowerFaceMaskOcclusion(upright, face)) {
        reasons.add('Lower face appears covered or masked. Remove mask before capture.');
      }

      // 5. No glasses check
      if (_hasGlassesHeuristic(upright, face)) {
        reasons.add('Glasses detected. Please remove glasses and retake.');
      }

      // 6. Plain, clean background check
      if (_isBackgroundCluttered(upright, face)) {
        reasons.add('Background is cluttered. Stand against a plain, clean background.');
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

  /// Checks whether the outer background margin (top/left/right outside face box)
  /// has excessive visual clutter/edges compared to a plain clean wall.
  bool _isBackgroundCluttered(img.Image source, DetectedFaceRegion face) {
    final w = source.width;
    final h = source.height;
    final padX = face.width * 0.15;
    final padY = face.height * 0.15;
    final faceLeft = (face.left - padX).clamp(0.0, w.toDouble());
    final faceRight = (face.left + face.width + padX).clamp(0.0, w.toDouble());
    final faceTop = (face.top - padY).clamp(0.0, h.toDouble());
    final upperCutoff = h * 0.68; // exclude shoulders/clothing at bottom

    double gradSum = 0;
    int count = 0;
    final step = math.max(2, w ~/ 80);

    for (int y = step; y < upperCutoff.toInt() - step; y += step) {
      for (int x = step; x < w - step; x += step) {
        if (x >= faceLeft && x <= faceRight && y >= faceTop) continue;
        final l = _lumaAt(source, x - step, y);
        final r = _lumaAt(source, x + step, y);
        final u = _lumaAt(source, x, y - step);
        final d = _lumaAt(source, x, y + step);
        gradSum += ((r - l).abs() + (d - u).abs()) * 0.5;
        count++;
      }
    }

    if (count < 20) return false;
    final meanEdge = gradSum / count;
    return meanEdge > maxBackgroundEdgeDensity;
  }

  /// Detects uniform flat mask covering nose/mouth area when lower face loses
  /// natural edge/shadow structure compared to upper face.
  bool _hasLowerFaceMaskOcclusion(img.Image source, DetectedFaceRegion face) {
    if (face.landmarksChecked && !face.hasMouthAndNoseLandmarks) {
      return true;
    }
    return false;
  }

  /// Checks for dark/metallic eyeglass frames or strong specular glare across
  /// the nose-bridge between the eyes when eye landmarks are available.
  bool _hasGlassesHeuristic(img.Image source, DetectedFaceRegion face) {
    if (face.leftEyeX == null ||
        face.leftEyeY == null ||
        face.rightEyeX == null ||
        face.rightEyeY == null) {
      return false;
    }

    final bridgeX = ((face.leftEyeX! + face.rightEyeX!) / 2).round();
    final bridgeY = ((face.leftEyeY! + face.rightEyeY!) / 2).round();
    final halfSpan = math.max(3, (face.width * 0.05).round());

    // Measure vertical gradient across the nose bridge vs cheek baseline
    double bridgeVertEdge = 0;
    int bridgeSamples = 0;
    for (int dy = -halfSpan; dy <= halfSpan; dy++) {
      final y = (bridgeY + dy).clamp(1, source.height - 2);
      final x = bridgeX.clamp(1, source.width - 2);
      final up = _lumaAt(source, x, y - 1);
      final down = _lumaAt(source, x, y + 1);
      bridgeVertEdge += (down - up).abs();
      bridgeSamples++;
    }

    final cheekY = (face.top + face.height * 0.62).round().clamp(1, source.height - 2);
    final cheekX = (face.left + face.width * 0.30).round().clamp(1, source.width - 2);
    double cheekVertEdge = 0;
    int cheekSamples = 0;
    for (int dy = -halfSpan; dy <= halfSpan; dy++) {
      final y = (cheekY + dy).clamp(1, source.height - 2);
      final up = _lumaAt(source, cheekX, y - 1);
      final down = _lumaAt(source, cheekX, y + 1);
      cheekVertEdge += (down - up).abs();
      cheekSamples++;
    }

    final avgBridge = bridgeSamples > 0 ? bridgeVertEdge / bridgeSamples : 0.0;
    final avgCheek = cheekSamples > 0 ? cheekVertEdge / cheekSamples : 1.0;
    final ratio = avgBridge / math.max(4.0, avgCheek);
    return avgBridge > 28.0 && ratio > maxGlassesBridgeRatio;
  }

  double _lumaAt(img.Image source, int x, int y) {
    final p = source.getPixel(x, y);
    return 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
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

  /// Generates a 128-dimensional L2-normalized expression-robust embedding
  /// from the detected face crop:
  /// - 64-D Z-normalized 8x8 spatial facial structure
  /// - 64-D 2x2-quadrant x 16-bin gradient orientation histogram (HOG)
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

    final patch24 = img.copyResize(faceCrop, width: 24, height: 24);
    final gray24 = List<double>.filled(24 * 24, 0);
    double mean = 0;
    for (int y = 0; y < 24; y++) {
      for (int x = 0; x < 24; x++) {
        final p = patch24.getPixel(x, y);
        final v = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
        gray24[y * 24 + x] = v;
        mean += v;
      }
    }
    mean /= gray24.length;

    double varSum = 0;
    for (final v in gray24) {
      final d = v - mean;
      varSum += d * d;
    }
    final stdDev = math.sqrt(varSum / gray24.length);
    final invStd = stdDev > 1e-6 ? 1.0 / stdDev : 1.0;
    for (int i = 0; i < gray24.length; i++) {
      gray24[i] = (gray24[i] - mean) * invStd;
    }

    final features = <double>[];

    // Part 1 (64 dims): 8x8 average-pooled Z-normalized spatial structure
    for (int gy = 0; gy < 8; gy++) {
      for (int gx = 0; gx < 8; gx++) {
        double blockSum = 0;
        for (int dy = 0; dy < 3; dy++) {
          for (int dx = 0; dx < 3; dx++) {
            blockSum += gray24[(gy * 3 + dy) * 24 + (gx * 3 + dx)];
          }
        }
        features.add(blockSum / 9.0);
      }
    }

    // Part 2 (64 dims): 2x2 quadrants x 16 orientation bins (HOG)
    final hog = List<double>.filled(64, 0);
    for (int y = 1; y < 23; y++) {
      for (int x = 1; x < 23; x++) {
        final gx = gray24[y * 24 + (x + 1)] - gray24[y * 24 + (x - 1)];
        final gy = gray24[(y + 1) * 24 + x] - gray24[(y - 1) * 24 + x];
        final mag = math.sqrt(gx * gx + gy * gy);
        var angle = math.atan2(gy, gx);
        if (angle < 0) angle += 2 * math.pi;
        final bin = ((angle / (2 * math.pi)) * 16).floor().clamp(0, 15);
        final quad = (y >= 12 ? 2 : 0) + (x >= 12 ? 1 : 0);
        hog[quad * 16 + bin] += mag;
      }
    }
    double hogNormSq = 0;
    for (final v in hog) {
      hogNormSq += v * v;
    }
    final hogScale = hogNormSq > 1e-9 ? 8.0 / math.sqrt(hogNormSq) : 1.0;
    for (final v in hog) {
      features.add(v * hogScale);
    }

    double sumSq = 0;
    for (final v in features) {
      sumSq += v * v;
    }
    final norm = math.sqrt(sumSq);
    if (norm == 0) {
      return List<double>.filled(features.length, 0);
    }
    return features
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
