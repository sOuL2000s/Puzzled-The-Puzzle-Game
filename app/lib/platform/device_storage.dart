// Picks the phone (dart:io) implementation, or a web stub when building for the website.
export 'device_storage_stub.dart' if (dart.library.io) 'device_storage_io.dart';
