import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../repository/game_repository.dart';
import 'game_screen.dart';
import 'splash_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.repo});

  final GameRepository repo;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _introKey = 'seen_offline_intro_v1';

  String? _error;
  bool _downloading = false;
  int _dlDone = 0;
  int _dlTotal = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _showIntroOnce();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Whenever the app comes back to the front, try to send any waiting scores.
    if (state == AppLifecycleState.resumed && widget.repo.canPlayOffline) {
      widget.repo.syncNow();
    }
  }

  Future<void> _refresh() async {
    try {
      await widget.repo.refresh();
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not reach the server.\n${friendlyError(e)}');
      }
    }
  }

  Future<void> _showIntroOnce() async {
    if (!widget.repo.canPlayOffline) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_introKey) ?? false) return;
    await prefs.setBool(_introKey, true);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Play offline'),
        content: const Text(
          'Puzzled works without internet. Your progress is kept on this phone.\n\n'
          'Internet is needed to save your scores permanently to your account. '
          'Scores you finish offline wait on this phone and are saved automatically '
          'as soon as you are back online.\n\n'
          'Tip: download puzzle pictures from this screen before you go offline.',
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got it')),
        ],
      ),
    );
  }

  Future<void> _play({required bool fresh}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => GameScreen(repo: widget.repo, startFresh: fresh)),
    );
    if (!mounted) return;
    _refresh();
  }

  void _reconnect() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const SplashScreen()),
    );
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _chooseDownload() async {
    final count = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('How many puzzles?'),
        children: [
          for (final n in const [10, 25, 50])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, n),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('$n puzzles'),
              ),
            ),
        ],
      ),
    );
    if (count != null) await _download(count);
  }

  Future<void> _download(int count) async {
    setState(() {
      _downloading = true;
      _dlDone = 0;
      _dlTotal = count;
    });
    try {
      final added = await widget.repo.downloadForOffline(
        count,
        onProgress: (done, total) {
          if (mounted) {
            setState(() {
              _dlDone = done;
              _dlTotal = total;
            });
          }
        },
      );
      if (!mounted) return;
      _snack(added > 0
          ? 'Saved $added new puzzle picture${added == 1 ? '' : 's'} for offline play.'
          : 'Those pictures are already saved on this phone.');
    } catch (e) {
      if (mounted) _snack(friendlyError(e));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  /// Shows what is waiting to sync, or that the phone is offline. Null when all is well.
  Widget? _statusBanner(ThemeData theme) {
    final repo = widget.repo;
    if (!repo.canPlayOffline) return null;

    final pending = repo.pendingCount;
    final String text;
    final IconData icon;
    if (pending > 0) {
      text = repo.syncing
          ? 'Saving your scores to your account…'
          : '$pending score${pending == 1 ? '' : 's'} saved on this phone only. '
              'Connect to the internet to save ${pending == 1 ? 'it' : 'them'} permanently.';
      icon = repo.syncing ? Icons.sync : Icons.cloud_off_outlined;
    } else if (repo.network == NetworkState.offline) {
      text = "You're offline. You can keep playing, and your progress stays on this phone. "
          'Connect to the internet to save scores permanently.';
      icon = Icons.wifi_off;
    } else {
      return null;
    }

    final bg = pending > 0 ? theme.colorScheme.tertiaryContainer : theme.colorScheme.secondaryContainer;
    final fg = pending > 0 ? theme.colorScheme.onTertiaryContainer : theme.colorScheme.onSecondaryContainer;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: fg),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: fg))),
        ],
      ),
    );
  }

  Widget _statsCard(ThemeData theme, Player p) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Level ${p.level}', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: p.nextLevelXp == 0 ? 0 : p.xp / p.nextLevelXp,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 6),
            Text('${p.xp} / ${p.nextLevelXp} XP'),
            const SizedBox(height: 12),
            Text('Puzzles solved: ${p.puzzlesSolved}'),
          ],
        ),
      ),
    );
  }

  Widget _offlineCard(ThemeData theme) {
    final repo = widget.repo;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.download_for_offline_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text('Play offline', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${repo.offlinePuzzleCount} puzzle picture${repo.offlinePuzzleCount == 1 ? '' : 's'} '
              'saved on this phone. Download more before you go offline. '
              'Downloading uses internet data.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            if (_downloading) ...[
              LinearProgressIndicator(value: _dlTotal == 0 ? null : _dlDone / _dlTotal),
              const SizedBox(height: 6),
              Text('Downloading $_dlDone of $_dlTotal…'),
            ] else
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _chooseDownload,
                  icon: const Icon(Icons.cloud_download_outlined),
                  label: const Text('Download puzzles'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.repo,
      builder: (context, _) => _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final theme = Theme.of(context);
    final repo = widget.repo;
    final p = repo.player;
    final banner = _statusBanner(theme);

    final List<Widget> middle;
    if (_error != null) {
      middle = [
        Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.error)),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _reconnect,
          icon: const Icon(Icons.refresh),
          label: const Text('Reconnect'),
        ),
      ];
    } else if (p == null) {
      middle = const [Center(child: CircularProgressIndicator())];
    } else {
      middle = [
        _statsCard(theme, p),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => _play(fresh: false),
          child: const Padding(
            padding: EdgeInsets.all(14),
            child: Text('Continue / Play'),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => _play(fresh: true),
          child: const Padding(
            padding: EdgeInsets.all(14),
            child: Text('New random puzzle'),
          ),
        ),
        if (repo.canPlayOffline) ...[
          const SizedBox(height: 24),
          _offlineCard(theme),
        ],
      ];
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Puzzled',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.displayMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Every puzzle is a new picture.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge,
                  ),
                  if (repo.canPlayOffline) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Internet is needed to save your scores permanently.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 24),
                  if (banner != null) ...[banner, const SizedBox(height: 16)],
                  ...middle,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
