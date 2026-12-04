import 'dart:io';
import 'dart:typed_data';

Future<T> withTempImageFile<T>(
  Uint8List bytes,
  Future<T> Function(String path) action,
) async {
  final file = File(
    '${Directory.systemTemp.path}/contineo_classroom_${DateTime.now().microsecondsSinceEpoch}.jpg',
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
