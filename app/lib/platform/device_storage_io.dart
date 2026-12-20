import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<Directory> _pictureDir() async {
  final base = await getApplicationSupportDirectory();
  final dir = Directory('${base.path}/offline_pictures');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// True if the host name resolves, which means the device has a working connection.
Future<bool> hostReachable(String host) async {
  try {
    final found = await InternetAddress.lookup(host).timeout(const Duration(seconds: 4));
    return found.isNotEmpty;
  } catch (_) {
    return false;
  }
}

Future<bool> storedFileExists(String name) async {
  final dir = await _pictureDir();
  return File('${dir.path}/$name').exists();
}

Future<Uint8List?> readStoredFile(String name) async {
  final dir = await _pictureDir();
  final file = File('${dir.path}/$name');
  if (!await file.exists()) return null;
  return file.readAsBytes();
}

Future<void> writeStoredFile(String name, Uint8List bytes) async {
  final dir = await _pictureDir();
  await File('${dir.path}/$name').writeAsBytes(bytes, flush: true);
}

Future<void> deleteStoredFile(String name) async {
  final dir = await _pictureDir();
  final file = File('${dir.path}/$name');
  if (await file.exists()) {
    await file.delete();
  }
}
