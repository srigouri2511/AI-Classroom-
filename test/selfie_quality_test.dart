import 'dart:typed_data';

import 'package:contineo_attendance/services/selfie_quality.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// Builds a JPEG for the tests: a black/white checkerboard (lots of edges) or
/// one flat grey level (no edges).
Uint8List makeJpeg({
  int size = 640,
  int? flat, // grey level 0..255; null means checkerboard
}) {
  final image = img.Image(width: size, height: size);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final v = flat ?? (((x ~/ 8) + (y ~/ 8)).isEven ? 255 : 0);
      image.setPixelRgb(x, y, v, v, v);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

void main() {
  test('a sharp, well lit, large photo passes', () {
    final result = assessSelfieBytes(makeJpeg());
    expect(result.issues, isEmpty);
    expect(result.isGood, isTrue);
    expect(result.message, isNull);
  });

  test('a flat mid-grey photo is reported as blurry', () {
    final result = assessSelfieBytes(makeJpeg(flat: 128));
    expect(result.issues, [QualityIssue.blurry]);
  });

  test('a dark photo is reported as too dark only', () {
    final result = assessSelfieBytes(makeJpeg(flat: 15));
    expect(result.issues, [QualityIssue.tooDark]);
  });

  test('a washed-out photo is reported as too bright only', () {
    final result = assessSelfieBytes(makeJpeg(flat: 245));
    expect(result.issues, [QualityIssue.tooBright]);
  });

  test('a low-resolution photo is reported as too small', () {
    final result = assessSelfieBytes(makeJpeg(size: 200));
    expect(result.issues, contains(QualityIssue.tooSmall));
  });

  test('bytes that are not an image are reported as unreadable', () {
    final result = assessSelfieBytes(Uint8List.fromList([1, 2, 3, 4]));
    expect(result.issues, [QualityIssue.unreadable]);
  });

  test('every issue has a message for the student', () {
    for (final issue in QualityIssue.values) {
      expect(issue.message, isNotEmpty);
    }
  });
}
