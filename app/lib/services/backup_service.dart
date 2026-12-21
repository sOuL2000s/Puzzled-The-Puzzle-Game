import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../api/api_client.dart';
import '../models/models.dart';

class BackupImportResult {
  BackupImportResult({
    required this.added,
    required this.alreadyHad,
    required this.skipped,
    required this.player,
  });

  final int added;
  final int alreadyHad;
  final int skipped;
  final Player player;
}

/// Exports your progress to a file, and restores it from one, on any device or browser.
class BackupService {
  static const _format = 'puzzled-backup';
  static const _batch = 20;

  /// Creates a backup and opens the share sheet. If sharing is not possible (some browsers),
  /// the backup is copied to the clipboard instead. Returns a message for the player.
  static Future<String> exportBackup() async {
    final data = await ApiClient().exportBackup();
    final text = const JsonEncoder.withIndent('  ').convert(data);
    final count = (data['completions'] as List).length;
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    final file = XFile.fromData(
      Uint8List.fromList(utf8.encode(text)),
      mimeType: 'application/json',
      name: 'puzzled-backup-$stamp.json',
    );
    final puzzles = '$count puzzle${count == 1 ? '' : 's'}';
    try {
      await Share.shareXFiles([file], subject: 'Puzzled backup');
      return 'Backup ready with $puzzles. Keep the file somewhere safe.';
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      return 'Your backup ($puzzles) is copied to the clipboard. Paste it into a file to keep it.';
    }
  }

  /// Lets the player choose a backup file and adds its puzzles to their account.
  /// Puzzles already on the account are skipped, so importing the same file twice is safe.
  /// Returns null if the player cancelled.
  static Future<BackupImportResult?> importBackup() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return null;

    final bytes = picked.files.single.bytes;
    if (bytes == null) {
      throw const FormatException("Couldn't read that file. Choose the backup you exported from Puzzled.");
    }

    Map<String, dynamic> data;
    try {
      data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    } catch (_) {
      throw const FormatException("That file isn't a Puzzled backup. Choose the .json file you exported.");
    }
    if (data['format'] != _format || data['completions'] is! List) {
      throw const FormatException("That file isn't a Puzzled backup. Choose the .json file you exported.");
    }

    final items = <PendingCompletion>[];
    var unreadable = 0;
    for (final raw in data['completions'] as List) {
      try {
        items.add(PendingCompletion.fromJson(raw as Map<String, dynamic>));
      } catch (_) {
        unreadable++;
      }
    }

    final api = ApiClient();
    var added = 0;
    var already = 0;
    var rejected = 0;
    Player? player;
    if (items.isEmpty) {
      player = (await api.syncCompletions(const [])).player;
    }
    for (var i = 0; i < items.length; i += _batch) {
      final chunk = items.sublist(i, math.min(i + _batch, items.length));
      final r = await api.syncCompletions(chunk);
      added += r.applied;
      already += r.duplicates;
      rejected += r.rejected;
      player = r.player;
    }

    return BackupImportResult(
      added: added,
      alreadyHad: already,
      skipped: unreadable + rejected,
      player: player!,
    );
  }
}
