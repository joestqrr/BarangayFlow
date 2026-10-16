// Fallback for platforms without web or dart:io (unreachable in practice).
Future<String> saveBytes(List<int> bytes, String filename) async {
  throw UnsupportedError('File download is not supported on this platform.');
}
