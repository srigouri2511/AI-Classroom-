import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Things that make a selfie unusable for enrolment.
enum QualityIssue { unreadable, tooSmall, tooDark, tooBright, blurry }

extension QualityIssueMessage on QualityIssue {
  /// Text shown to the student, telling them what to change.
  String get message {
    switch (this) {
      case QualityIssue.unreadable:
        return 'We could not read that photo. Please try again.';
      case QualityIssue.tooSmall:
        return 'The photo quality is too low. Please try again.';
      case QualityIssue.tooDark:
        return 'It is too dark. Move to a brighter place or face the light.';
      case QualityIssue.tooBright:
        return 'It is too bright. Avoid strong light directly on your face '
            'or a bright window behind you.';
      case QualityIssue.blurry:
        return 'The photo is blurry. Hold the phone steady and try again.';
    }
  }
}

class QualityResult {
  const QualityResult(this.issues);

  static const good = QualityResult([]);

  final List<QualityIssue> issues;

  bool get isGood => issues.isEmpty;

  /// One problem at a time is easier to act on than a list.
  String? get message => issues.isEmpty ? null : issues.first.message;
}

/// Limits used by [BasicSelfieQualityChecker].
///
/// TODO(tuning): these are starting values, not measured ones. Tune them on
/// real phone selfies (different lighting, different phones) during the
/// build-core phase, and record the final numbers in the accuracy report.
class QualityThresholds {
  const QualityThresholds({
    this.minShortSide = 480,
    this.minBrightness = 60,
    this.maxBrightness = 200,
    this.minSharpness = 40,
  });

  /// Shortest side of the photo in pixels.
  final int minShortSide;

  /// Average brightness, 0 (black) to 255 (white).
  final double minBrightness;
  final double maxBrightness;

  /// Variance of the Laplacian of the (downscaled) greyscale image.
  /// Low values mean few edges, i.e. a blurry or empty picture.
  final double minSharpness;
}

abstract class SelfieQualityChecker {
  Future<QualityResult> check(Uint8List jpegBytes);
}

/// Quality checks that run on the phone and need no machine-learning model:
/// resolution, brightness and sharpness.
///
/// NOT checked yet: that exactly one face is in the frame, and that it is
/// roughly centred and facing the camera. That needs the face detector chosen
/// for the recognition engine (WP3; the briefing suggests YuNet via OpenCV
/// Zoo). When it is ready, add it as another [SelfieQualityChecker] and
/// combine the results. Until then the on-screen oval only guides the student.
class BasicSelfieQualityChecker implements SelfieQualityChecker {
  const BasicSelfieQualityChecker();

  @override
  Future<QualityResult> check(Uint8List jpegBytes) {
    // Decoding a photo is slow; keep it off the UI thread.
    return compute(_assessWithDefaults, jpegBytes);
  }
}

QualityResult _assessWithDefaults(Uint8List bytes) =>
    assessSelfieBytes(bytes);

/// The actual checks. A plain function so it can run in an isolate and be
/// unit-tested directly.
QualityResult assessSelfieBytes(
  Uint8List bytes, [
  QualityThresholds thresholds = const QualityThresholds(),
]) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    decoded = null;
  }
  if (decoded == null) {
    return const QualityResult([QualityIssue.unreadable]);
  }

  final image = img.bakeOrientation(decoded);
  final issues = <QualityIssue>[];

  if (math.min(image.width, image.height) < thresholds.minShortSide) {
    issues.add(QualityIssue.tooSmall);
  }

  // Work on a small copy: fast, and enough to judge light and sharpness.
  final small =
      image.width > 320 ? img.copyResize(image, width: 320) : image;
  final w = small.width;
  final h = small.height;

  final luma = Float64List(w * h);
  var sum = 0.0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = small.getPixel(x, y);
      final l = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
      luma[y * w + x] = l;
      sum += l;
    }
  }
  final mean = sum / (w * h);

  var lightingOk = true;
  if (mean < thresholds.minBrightness) {
    issues.add(QualityIssue.tooDark);
    lightingOk = false;
  } else if (mean > thresholds.maxBrightness) {
    issues.add(QualityIssue.tooBright);
    lightingOk = false;
  }

  // A very dark or washed-out picture also has few edges. Reporting "blurry"
  // on top of "too dark" would send the student the wrong way, so only judge
  // sharpness when the lighting is fine.
  if (lightingOk && w >= 3 && h >= 3) {
    var lapSum = 0.0;
    var lapSumSq = 0.0;
    var n = 0;
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final lap =
            luma[i - w] + luma[i + w] + luma[i - 1] + luma[i + 1] - 4 * luma[i];
        lapSum += lap;
        lapSumSq += lap * lap;
        n++;
      }
    }
    final variance = lapSumSq / n - math.pow(lapSum / n, 2);
    if (variance < thresholds.minSharpness) {
      issues.add(QualityIssue.blurry);
    }
  }

  return QualityResult(issues);
}
