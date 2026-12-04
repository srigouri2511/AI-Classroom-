import 'dart:typed_data';

Future<T> withTempImageFile<T>(
  Uint8List bytes,
  Future<T> Function(String path) action,
) {
  throw UnsupportedError('Temporary file face detection is only supported on IO platforms.');
}

Future<void> deleteFileIfExists(String? path) async {}
