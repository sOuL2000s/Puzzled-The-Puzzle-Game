import 'dart:async';

import 'package:flutter/material.dart';

import '../platform/app_installer.dart';
import '../services/update_service.dart';

/// Opens the "Check for updates" dialog.
Future<void> showUpdateCheck(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false, // so a stray tap can't stop a download
    builder: (_) => const _UpdateDialog(),
  );
}

enum _Step { checking, checkFailed, upToDate, available, downloading, needsPermission, readyToInstall, installing }

/// Checks for a new version, downloads it and hands it to Android to install, all without leaving the app.
class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog();

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> with WidgetsBindingObserver {
  _Step _step = _Step.checking;
  UpdateInfo? _info;
  String? _problem;
  int _received = 0;
  int? _total;
  String? _file;
  Completer<void>? _cancel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    listenForInstallResult();
    _stopDownload();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the settings page: carry on by itself if installs are now allowed.
    if (state == AppLifecycleState.resumed && _step == _Step.needsPermission) _install(askAgain: false);
  }

  void _go(_Step step, {String? problem}) {
    if (!mounted) return;
    setState(() {
      _step = step;
      _problem = problem;
    });
  }

  Future<void> _check() async {
    _go(_Step.checking);
    try {
      final info = await UpdateService.check();
      _info = info;
      _go(info.updateAvailable ? _Step.available : _Step.upToDate);
    } on UpdateException catch (e) {
      _go(_Step.checkFailed, problem: e.message);
    } catch (_) {
      _go(_Step.checkFailed, problem: 'Something went wrong while checking for updates. Please try again.');
    }
  }

  void _stopDownload() {
    final cancel = _cancel;
    if (cancel != null && !cancel.isCompleted) cancel.complete();
    _cancel = null;
  }

  Future<void> _download() async {
    final info = _info!;
    final cancel = Completer<void>();
    _cancel = cancel;
    _received = 0;
    _total = info.apkBytes;
    _go(_Step.downloading);
    var shownPercent = -1;
    try {
      _file = await downloadUpdate(
        Uri.parse(info.apkUrl!),
        version: info.latestVersion,
        expectedBytes: info.apkBytes,
        cancelled: cancel.future,
        onProgress: (received, total) {
          _received = received;
          _total = total;
          // Thousands of small pieces arrive; redraw only when the number on screen would change.
          final percent = total == null || total == 0 ? received ~/ 100000 : received * 100 ~/ total;
          if (percent != shownPercent && mounted && !cancel.isCompleted) {
            shownPercent = percent;
            setState(() {});
          }
        },
      );
      if (cancel.isCompleted) return;
      _cancel = null;
      await _install();
    } catch (_) {
      if (cancel.isCompleted) return; // stopped by the player
      _cancel = null;
      _go(_Step.available, problem: 'The download stopped. Check your connection and free space, then try again.');
    }
  }

  Future<void> _install({bool askAgain = true}) async {
    final file = _file;
    if (file == null || !mounted) return;
    try {
      if (!await canInstallUpdates()) {
        if (askAgain) _go(_Step.needsPermission);
        return;
      }
      listenForInstallResult(
        onCancelled: () => _go(_Step.readyToInstall),
        onFailed: (reason) => _go(
          _Step.readyToInstall,
          problem: "Android couldn't install the update${reason == null || reason.isEmpty ? '.' : ': $reason'}",
        ),
      );
      _go(_Step.installing);
      await installUpdate(file);
    } catch (_) {
      _go(_Step.readyToInstall, problem: "Couldn't open Android's installer. Please try again.");
    }
  }

  Future<void> _openSettings() async {
    try {
      await openInstallSettings();
    } catch (_) {
      _go(
        _Step.needsPermission,
        problem: "Couldn't open that setting. Look for \"Install unknown apps\" in your phone's settings.",
      );
    }
  }

  Future<void> _openReleasePage() async {
    var opened = false;
    try {
      opened = await UpdateService.openReleasePage(_info!);
    } catch (_) {
      // Reported below.
    }
    if (!opened) _go(_Step.available, problem: "Couldn't open the release page. Try again in a moment.");
  }

  String _shortNotes(String notes) {
    final text = notes.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.length <= 280 ? text : '${text.substring(0, 277)}…';
  }

  static String _megabytes(int bytes) => (bytes / 1000000).toStringAsFixed(1);

  Widget _centred(ThemeData theme, {Widget? top, required String title, String? detail}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (top != null) ...[top, const SizedBox(height: 14)],
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (detail != null) ...[const SizedBox(height: 6), Text(detail, textAlign: TextAlign.center)],
      ],
    );
  }

  Widget _content(ThemeData theme) {
    final info = _info;
    switch (_step) {
      case _Step.checking:
        return _centred(theme, top: const CircularProgressIndicator(), title: 'Looking for a new version…');
      case _Step.checkFailed:
        return const SizedBox.shrink(); // the problem itself is shown below
      case _Step.upToDate:
        return _centred(
          theme,
          top: Icon(Icons.check_circle_rounded, size: 48, color: theme.colorScheme.primary),
          title: "You're up to date!",
          detail: 'Version ${info!.currentVersion} is the newest release.',
        );
      case _Step.available:
        final inApp = UpdateService.canInstallInApp(info!);
        final size = info.apkBytes == null ? '' : ' (${_megabytes(info.apkBytes!)} MB)';
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Version ${info.latestVersion} is ready!',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text('You have ${info.currentVersion}.'),
            if (info.notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(_shortNotes(info.notes), maxLines: 6, overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 12),
            Text(
              inApp
                  ? 'Puzzled downloads the update$size here, then Android asks you to confirm. Your progress is kept.'
                  : 'See the release page for this version.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        );
      case _Step.downloading:
        final total = _total;
        final known = total != null && total > 0;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Downloading version ${info!.latestVersion}',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              minHeight: 10,
              value: known ? (_received / total).clamp(0.0, 1.0).toDouble() : null,
              semanticsLabel: 'Download progress',
            ),
            const SizedBox(height: 8),
            Text(
              known
                  ? '${_received * 100 ~/ total}% · ${_megabytes(_received)} of ${_megabytes(total)} MB'
                  : '${_megabytes(_received)} MB',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        );
      case _Step.needsPermission:
        return _centred(
          theme,
          title: 'One permission needed',
          detail: 'The update is downloaded. Tap Open settings, allow Puzzled to install apps, then come back here.',
        );
      case _Step.readyToInstall:
        return _centred(
          theme,
          title: 'Version ${info!.latestVersion} is ready to install',
          detail: "It is already downloaded, so this won't use any more data.",
        );
      case _Step.installing:
        return _centred(
          theme,
          top: const CircularProgressIndicator(),
          title: 'Installing…',
          detail: 'Tap Update when Android asks. Puzzled will close to finish; open it again afterwards.',
        );
    }
  }

  List<Widget> _actions() {
    Widget close(String label) => TextButton(onPressed: () => Navigator.pop(context), child: Text(label));
    switch (_step) {
      case _Step.checking:
        return [close('Cancel')];
      case _Step.checkFailed:
        return [close('Close'), FilledButton(onPressed: _check, child: const Text('Try again'))];
      case _Step.upToDate:
        return [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))];
      case _Step.available:
        return [
          close('Later'),
          if (UpdateService.canInstallInApp(_info!))
            FilledButton.icon(
              onPressed: _download,
              icon: const Icon(Icons.download_rounded),
              label: const Text('Update now'),
            )
          else
            FilledButton(onPressed: _openReleasePage, child: const Text('View release')),
        ];
      case _Step.downloading:
        return [
          TextButton(
            onPressed: () {
              _stopDownload();
              _go(_Step.available);
            },
            child: const Text('Stop'),
          ),
        ];
      case _Step.needsPermission:
        return [close('Later'), FilledButton(onPressed: _openSettings, child: const Text('Open settings'))];
      case _Step.readyToInstall:
        return [close('Later'), FilledButton(onPressed: _install, child: const Text('Install'))];
      case _Step.installing:
        return [close('Hide')];
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final problem = _problem;
    return PopScope(
      canPop: _step != _Step.downloading, // the back button shouldn't lose a download; Stop does that
      child: AlertDialog(
        scrollable: true,
        icon: Icon(Icons.system_update_alt_rounded, size: 40, color: theme.colorScheme.primary),
        title: const Text('Check for updates', textAlign: TextAlign.center),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _content(theme),
              if (problem != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    problem,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.colorScheme.error, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: _actions(),
      ),
    );
  }
}
