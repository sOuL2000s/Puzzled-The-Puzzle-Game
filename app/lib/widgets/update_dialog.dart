import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/update_service.dart';

/// Opens the "Check for updates" dialog.
Future<void> showUpdateCheck(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _UpdateDialog(),
  );
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog();

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  late final Future<UpdateInfo> _check = UpdateService.check();
  bool _opening = false;

  Future<void> _download(UpdateInfo info) async {
    setState(() => _opening = true);
    final opened = await UpdateService.openDownload(info);
    if (!mounted) return;
    setState(() => _opening = false);
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't open the download. Try again in a moment.")),
      );
    }
  }

  String _shortNotes(String notes) {
    final text = notes.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.length <= 280 ? text : '${text.substring(0, 277)}…';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;

    return FutureBuilder<UpdateInfo>(
      future: _check,
      builder: (context, snap) {
        Widget content;
        List<Widget> actions;

        if (snap.connectionState != ConnectionState.done) {
          content = const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 8),
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Asking GitHub for the latest build…', textAlign: TextAlign.center),
            ],
          );
          actions = [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))];
        } else if (snap.hasError) {
          final error = snap.error;
          content = Text(
            error is UpdateException
                ? error.message
                : 'Something went wrong while checking for updates. Please try again.',
          );
          actions = [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))];
        } else {
          final info = snap.data!;
          if (!info.updateAvailable) {
            content = Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('🎉', style: TextStyle(fontSize: 48)),
                const SizedBox(height: 8),
                Text(
                  "You're up to date!",
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text('Version ${info.currentVersion} is the newest release.', textAlign: TextAlign.center),
              ],
            );
            actions = [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))];
          } else {
            content = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Version ${info.latestVersion} is ready!',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text('You have ${info.currentVersion}.', style: theme.textTheme.bodyMedium),
                if (info.notes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(_shortNotes(info.notes), maxLines: 6, overflow: TextOverflow.ellipsis),
                ],
                const SizedBox(height: 12),
                Text(
                  isAndroid
                      ? 'The app downloads from GitHub. When it finishes, open the file to install. Android may ask you to allow installs from your browser first.'
                      : 'Opens the release page on GitHub.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            );
            actions = [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Later')),
              FilledButton.icon(
                onPressed: _opening ? null : () => _download(info),
                icon: const Icon(Icons.download_rounded),
                label: Text(isAndroid && info.apkUrl != null ? 'Download' : 'View release'),
              ),
            ];
          }
        }

        return AlertDialog(
          icon: Icon(Icons.system_update_alt_rounded, size: 40, color: theme.colorScheme.primary),
          title: const Text('Check for updates', textAlign: TextAlign.center),
          content: content,
          actions: actions,
        );
      },
    );
  }
}
