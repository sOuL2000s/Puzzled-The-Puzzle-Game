import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class UpdateException implements Exception {
  UpdateException(this.message);
  final String message;

  @override
  String toString() => message;
}

class UpdateInfo {
  UpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseName,
    required this.pageUrl,
    required this.apkUrl,
    required this.notes,
  });

  final String currentVersion;
  final String latestVersion;
  final String releaseName;
  final String pageUrl; // the release page on GitHub
  final String? apkUrl; // direct download of the Android app, if the release has one
  final String notes;

  bool get updateAvailable => compareVersions(latestVersion, currentVersion) > 0;
}

/// Compares "1.10.0" and "1.9.3" numerically. Returns >0 if a is newer, 0 if equal, <0 if older.
int compareVersions(String a, String b) {
  List<int> parts(String v) {
    final clean = v.replaceFirst(RegExp(r'^[vV]'), '').split('+').first;
    return clean.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  }

  final x = parts(a);
  final y = parts(b);
  final len = x.length > y.length ? x.length : y.length;
  for (var i = 0; i < len; i++) {
    final xi = i < x.length ? x[i] : 0;
    final yi = i < y.length ? y[i] : 0;
    if (xi != yi) return xi - yi;
  }
  return 0;
}

/// Checks GitHub for the newest published release of the app.
class UpdateService {
  static const repo = String.fromEnvironment(
    'GITHUB_REPO',
    defaultValue: 'sOuL2000s/Puzzled-The-Puzzle-Game',
  );

  static Future<UpdateInfo> check() async {
    final info = await PackageInfo.fromPlatform();
    http.Response res;
    try {
      res = await http
          .get(
            Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
            headers: const {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      throw UpdateException('Could not reach GitHub. Check your internet connection and try again.');
    }
    if (res.statusCode == 404) {
      throw UpdateException("No release has been published yet. You're on the newest build we have!");
    }
    if (res.statusCode != 200) {
      throw UpdateException('GitHub replied with an error (${res.statusCode}). Please try again later.');
    }

    final j = jsonDecode(res.body) as Map<String, dynamic>;
    final tag = (j['tag_name'] as String?) ?? '0.0.0';
    String? apk;
    for (final a in (j['assets'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final name = ((a['name'] as String?) ?? '').toLowerCase();
      if (name.endsWith('.apk')) apk = a['browser_download_url'] as String?;
    }

    return UpdateInfo(
      currentVersion: info.version,
      latestVersion: tag.replaceFirst(RegExp(r'^[vV]'), ''),
      releaseName: (j['name'] as String?)?.trim().isNotEmpty == true ? j['name'] as String : tag,
      pageUrl: (j['html_url'] as String?) ?? 'https://github.com/$repo/releases',
      apkUrl: apk,
      notes: ((j['body'] as String?) ?? '').trim(),
    );
  }

  /// Android: downloads the APK from GitHub through the browser, then the player taps it to install.
  /// Other platforms (iOS cannot install an app from a file): opens the release page instead.
  static Future<bool> openDownload(UpdateInfo info) {
    final useApk = defaultTargetPlatform == TargetPlatform.android && info.apkUrl != null;
    final url = useApk ? info.apkUrl! : info.pageUrl;
    return launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }
}
