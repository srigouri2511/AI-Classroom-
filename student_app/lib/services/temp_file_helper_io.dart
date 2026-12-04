import 'dart:io';
import 'dart:typed_data';

Future<T> withTempImageFile<T>(
  Uint8List bytes,
  Future<T> Function(String path) action,
) async {
  final file = File(
    '${Directory.systemTemp.path}/contineo_face_${DateTime.now().microsecondsSinceEpoch}.jpg',
  );
  await file.writeAsBytes(bytes, flush: true);
  try {
    return await action(file.path);
  } finally {
    if (await file.exists()) {
      await file.delete().catchError((_) => file);
    }
  }
}

Future<void> deleteFileIfExists(String? path) async {
  if (path == null || path.isEmpty) return;
  final file = File(path);
  if (await file.exists()) {
    await file.delete().catchError((_) => file);
  }
}
