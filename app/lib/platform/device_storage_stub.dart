import 'dart:typed_data';

// Website build: there is no phone storage, and the website always needs internet.

Future<bool> hostReachable(String host) async => false;

Future<bool> storedFileExists(String name) async => false;

Future<Uint8List?> readStoredFile(String name) async => null;

Future<void> writeStoredFile(String name, Uint8List bytes) async {
  throw UnsupportedError('Offline storage is not available on the web.');
}

Future<void> deleteStoredFile(String name) async {}
