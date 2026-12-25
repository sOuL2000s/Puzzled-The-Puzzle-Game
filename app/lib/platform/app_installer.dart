// Downloads and installs app updates. Android only; the website and iOS never call it.
export 'app_installer_stub.dart' if (dart.library.io) 'app_installer_io.dart';
