// The laptop camera exists only in the browser, so other builds use a version that does nothing.
export 'webcam_stub.dart' if (dart.library.js_interop) 'webcam_web.dart';
