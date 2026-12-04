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

  /// Generates the exact same 128-dimensional L2-normalized spatial + gradient
  /// descriptor used in WP1 so classroom faces match WP1 stored face vectors.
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
