// Website build: there is nothing to install.

Future<String> downloadUpdate(
  Uri url, {
  required String version,
  required int? expectedBytes,
  required void Function(int received, int? total) onProgress,
  required Future<void> cancelled,
}) async {
  throw UnsupportedError('Updates are not installed on the web.');
}

Future<bool> canInstallUpdates() async => false;

Future<void> openInstallSettings() async {}

Future<void> installUpdate(String path) async {
  throw UnsupportedError('Updates are not installed on the web.');
}

void listenForInstallResult({void Function()? onCancelled, void Function(String? reason)? onFailed}) {}
