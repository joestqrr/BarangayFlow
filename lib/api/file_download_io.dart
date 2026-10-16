import 'dart:io';

/// Writes the already-authenticated bytes to the temp dir (desktop/mobile).
Future<String> saveBytes(List<int> bytes, String filename) async {
  final safe = filename.replaceAll(RegExp(r'[^\w.\- ]'), '_');
  final file = File('${Directory.systemTemp.path}/bf_$safe');
  await file.writeAsBytes(bytes);
  return 'Saved to ${file.path}';
}
