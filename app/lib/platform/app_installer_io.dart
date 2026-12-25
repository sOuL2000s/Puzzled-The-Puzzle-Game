import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'file_download.dart';

const _channel = MethodChannel('puzzled/installer'); // native/android/MainActivity.kt

/// Downloads the new version into the app's own temporary folder and returns where it is.
/// Only the newest download is kept. A finished one is used again instead of downloading twice.
Future<String> downloadUpdate(
  Uri url, {
  required String version,
  required int? expectedBytes,
  required void Function(int received, int? total) onProgress,
  required Future<void> cancelled,
}) async {
  final temp = await getTemporaryDirectory();
  final safeVersion = version.replaceAll(RegExp('[^A-Za-z0-9._-]'), '_');
  final file = await downloadFile(
    url,
    File('${temp.path}/updates/Puzzled-$safeVersion.apk'),
    expectedBytes: expectedBytes,
    onProgress: onProgress,
    cancelled: cancelled,
  );
  return file.path;
}

/// Whether the player has allowed Puzzled to install apps.
Future<bool> canInstallUpdates() async => await _channel.invokeMethod<bool>('canInstall') ?? false;

/// Opens the phone's setting where the player can allow it.
Future<void> openInstallSettings() => _channel.invokeMethod<void>('openSettings');

/// Hands the file to Android, which asks the player to confirm. Android itself refuses a file that
/// is damaged, or that is not signed with the same key as the installed app.
Future<void> installUpdate(String path) => _channel.invokeMethod<void>('install', {'path': path});

/// Reports what happened on Android's install screen. Call with no arguments to stop listening.
/// There is no "succeeded": Android closes the app to replace it.
void listenForInstallResult({void Function()? onCancelled, void Function(String? reason)? onFailed}) {
  if (onCancelled == null && onFailed == null) {
    _channel.setMethodCallHandler(null);
    return;
  }
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'cancelled') onCancelled?.call();
    if (call.method == 'failed') onFailed?.call(call.arguments as String?);
  });
}
