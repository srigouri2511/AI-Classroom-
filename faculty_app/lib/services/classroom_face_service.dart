import 'dart:math' as math;
import 'dart:typed_data';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import '../models/faculty_models.dart';
import 'temp_file_helper_stub.dart'
    if (dart.library.io) 'temp_file_helper_io.dart';

class DetectedFaceBox {
  final double left;
  final double top;
  final double width;
  final double height;

  const DetectedFaceBox({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });
}

abstract class ClassroomFaceDetector {
  Future<List<DetectedFaceBox>> detectFaces({
    required Uint8List imageBytes,
    String? filePath,
  });

  Future<void> dispose();
}

class MlKitClassroomFaceDetector implements ClassroomFaceDetector {
  final FaceDetector _detector = FaceDetector(
    options: FaceDetectorOptions(
      performanceMode: FaceDetectorMode.fast,
      minFaceSize: 0.04,
    ),
  );

  @override
  Future<List<DetectedFaceBox>> detectFaces({
    required Uint8List imageBytes,
    String? filePath,
  }) async {
    Future<List<DetectedFaceBox>> runOnPath(String path) async {
      final inputImage = InputImage.fromFilePath(path);
      final faces = await _detector.processImage(inputImage);
      return faces
          .map(
            (f) => DetectedFaceBox(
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

class GroupPhotoExtractionSummary {
  final List<UploadedGroupPhoto> updatedPhotos;
  final List<List<double>> probeVectors;
  final int totalFacesDetected;

  const GroupPhotoExtractionSummary({
    required this.updatedPhotos,
    required this.probeVectors,
    required this.totalFacesDetected,
  });
}

class ClassroomFaceService {
  final ClassroomFaceDetector _faceDetector;

  ClassroomFaceService({ClassroomFaceDetector? faceDetector})
      : _faceDetector = faceDetector ?? MlKitClassroomFaceDetector();

  Future<GroupPhotoExtractionSummary> extractClassroomProbeVectors(
    List<UploadedGroupPhoto> photos,
  ) async {
    final allVectors = <List<double>>[];
    final updated = <UploadedGroupPhoto>[];

    for (final photo in photos) {
      final rawDecoded = img.decodeImage(photo.bytes);
      if (rawDecoded == null) {
        updated.add(photo.copyWith(detectedFaceCount: 0));
        continue;
      }

      var upright = img.bakeOrientation(rawDecoded);
      if (upright.width > 1280 || upright.height > 1280) {
        upright = upright.width >= upright.height
            ? img.copyResize(upright, width: 1280)
            : img.copyResize(upright, height: 1280);
      }
      final normalizedJpg =
          Uint8List.fromList(img.encodeJpg(upright, quality: 92));

      final faces = await _faceDetector.detectFaces(
        imageBytes: normalizedJpg,
        filePath: photo.filePath,
      );

      for (final face in faces) {
        allVectors.add(_extractFaceEmbedding(upright, face));
      }

      updated.add(photo.copyWith(detectedFaceCount: faces.length));
    }

    return GroupPhotoExtractionSummary(
      updatedPhotos: updated,
      probeVectors: allVectors,
      totalFacesDetected: allVectors.length,
    );
  }

  /// Generates the exact same 128-dimensional L2-normalized expression-robust
  /// descriptor used in WP1 (64-D Z-normalized structure + 64-D 2x2 HOG).
  List<double> _extractFaceEmbedding(img.Image source, DetectedFaceBox face) {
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
