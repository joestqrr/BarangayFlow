// Platform switch for the Google reCAPTCHA v2 checkbox.
//
// Web: a real checkbox hosted by the API and embedded in an iframe.
// Mobile/tests: a stub, because the Flutter build that is demoed is the web
// build. The server still verifies every token; a stub token is rejected when
// RECAPTCHA_ENABLED=1.
export 'recaptcha_stub.dart'
    if (dart.library.js_interop) 'recaptcha_web.dart';
