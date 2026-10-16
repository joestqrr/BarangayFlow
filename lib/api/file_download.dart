// Platform save for authenticated staff downloads.
// Web triggers a browser download; desktop/mobile write to the temp dir.
// No new dependencies: conditional export keeps `dart:html` out of IO builds.
export 'file_download_stub.dart'
    if (dart.library.html) 'file_download_web.dart'
    if (dart.library.io) 'file_download_io.dart';
