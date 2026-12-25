import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../models/models.dart';
import '../repository/game_repository.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import 'account_screen.dart';
import 'auth_screen.dart';
import 'friends_screen.dart';
import 'game_screen.dart';
import 'leaderboard_screen.dart';
import 'splash_screen.dart';

const _playLines = [
  'Every puzzle is a brand-new picture.',
  'Your tiles are getting restless.',
  'Slide, swap, scheme.',
  'Today is a great day to out-puzzle yourself.',
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.repo});

  final GameRepository repo;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _introKey = 'seen_offline_intro_v1';

  String? _error;
  DailyStatus? _daily;
  String? _dailyError;
  Puzzle? _unfinished; // the random puzzle the player can carry on with, if any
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
    // Coming back to the app: try to send any waiting scores.
    if (state == AppLifecycleState.resumed && widget.repo.canPlayOffline) {
      widget.repo.syncNow();
    }
  }

  Future<void> _loadDaily() async {
    try {
      final status = await widget.repo.dailyStatus();
      if (mounted)
        setState(() {
          _daily = status;
          _dailyError = null;
        });
    } catch (e) {
      if (mounted) setState(() => _dailyError = friendlyError(e));
    }
  }

  /// Finds out whether there is a puzzle to carry on with, so the main button can say so.
  Future<void> _loadUnfinished() async {
    Puzzle? found;
    try {
      found = await widget.repo.resumePuzzle();
    } catch (_) {
      // Not worth an error message: the button simply says "Play".
    }
    if (mounted) setState(() => _unfinished = found);
  }

  Future<void> _refresh() async {
    _loadDaily();
    _loadUnfinished();
    try {
      await widget.repo.refresh();
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.status == 401) {
        // The login expired and has been cleared. Try again, now as a guest.
        await _refresh();
      } else {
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
      builder: (dialogContext) => AlertDialog(
        icon: const AppLogo(size: 56, glow: false),
        title: const Text('Puzzled works offline!', textAlign: TextAlign.center),
        content: const Text(
          'Play without internet. Your progress is kept on this phone.\n\n'
          'Internet is needed to save your scores permanently to your account. '
          'Scores you finish offline wait here and save automatically once you are back online.\n\n'
          'Tip: download some puzzle pictures before you head off somewhere with no signal.',
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text("Let's go!")),
        ],
      ),
    );
  }

  Future<void> _playDaily() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => GameScreen(repo: widget.repo, daily: true)),
    );
    if (!mounted) return;
    _refresh();
  }

  /// Today's challenge: one picture for everyone, and a streak for finishing it.
  Widget _dailyCard(ThemeData theme) {
    final d = _daily;
    final muted = theme.colorScheme.onSurfaceVariant;
    final String detail;
    final String buttonText;
    final VoidCallback? onPressed;
    if (d == null) {
      detail = _dailyError ?? 'Loading…';
      final failed = _dailyError != null;
      buttonText = failed ? 'Try again' : "Today's challenge";
      onPressed = failed ? _loadDaily : null;
    } else {
      detail = d.streak > 0
          ? '${d.streak}-day streak · best ${d.bestStreak}'
          : d.bestStreak > 0
              ? 'Finish it today to start a new streak · best ${d.bestStreak}'
              : 'Finish it today to start a streak';
      final done = d.status == 'completed';
      final inProgress = d.status == 'in_progress';
      buttonText = done
          ? 'Done! Back tomorrow'
          : inProgress
              ? "Continue today's challenge"
              : "Play today's challenge";
      onPressed = done ? null : _playDaily;
    }

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.wb_sunny_rounded, color: kSun),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Today's challenge",
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'One picture for everyone, every day. Finish it to keep your streak going.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              if (d != null && d.streak > 0) ...[
                const Icon(Icons.local_fire_department_rounded, size: 18, color: kCoral),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.tonal(onPressed: onPressed, child: Text(buttonText)),
        ],
      ),
    );
  }

  Future<void> _play({required bool fresh}) async {
    final current = _unfinished;
    if (fresh && current != null && current.moves > 0) {
      if (!await confirmLeavePuzzle(context, current) || !mounted) return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => GameScreen(repo: widget.repo, startFresh: fresh)),
    );
    if (!mounted) return;
    _refresh();
  }

  void _openAccount() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => AccountScreen(repo: widget.repo)),
    ).then((_) {
      if (mounted) _refresh();
    });
  }

  void _openLeaderboard() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const LeaderboardScreen()),
    );
  }

  void _openAuth({required bool signup}) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => AuthScreen(startInSignup: signup)),
    );
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _chooseDownload() async {
    final count = await showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('How many puzzles?'),
        contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        children: [
          for (final n in const [10, 25, 50])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, n),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                child: Text('$n puzzles', style: const TextStyle(fontWeight: FontWeight.w600)),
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

  /// Status for scores waiting to save, or for being offline. Null when everything is fine.
  Widget? _syncBanner(ThemeData theme) {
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
      icon = repo.syncing ? Icons.sync_rounded : Icons.cloud_off_rounded;
    } else if (repo.network == NetworkState.offline) {
      text = "You're offline, but you can keep playing. Your progress stays on this phone, "
          'and scores save to your account once you are back online.';
      icon = Icons.wifi_off_rounded;
    } else {
      return null;
    }
    return _Banner(
      icon: icon,
      text: text,
      warm: pending > 0,
    );
  }

  /// Level, stats and the main button: everything needed to start playing, in one card.
  Widget _heroCard(ThemeData theme) {
    final p = widget.repo.player;
    final session = Session.current;
    final unfinished = _unfinished;
    final double progress = p == null || p.nextLevelXp == 0 ? 0.0 : (p.xp / p.nextLevelXp).clamp(0.0, 1.0).toDouble();

    return SoftCard(
      padding: const EdgeInsets.all(20),
      gradient: kBrandGradient,
      child: LayoutBuilder(
        builder: (context, box) {
          // The badge scales with the card, so it stays in proportion on phones and wide screens.
          final ring = (box.maxWidth * 0.28).clamp(76.0, 128.0).toDouble();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _LevelRing(
                    size: ring,
                    level: p?.level ?? 1,
                    progress: p == null ? null : progress,
                  ),
                  SizedBox(width: ring * 0.18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.isLoggedIn ? 'Hey, ${session.displayName}!' : 'Ready to puzzle?',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p == null
                              ? 'Loading your stats…'
                              : '${formatCount(math.max(0, p.nextLevelXp - p.xp))} XP to level ${p.level + 1}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: MediaQuery.textScalerOf(context).scale(42),
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: WittyLine(
                              lines: _playLines,
                              align: TextAlign.left,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: Colors.white.withValues(alpha: 0.88),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: StatStrip(
                  onGradient: true,
                  items: [
                    StatItem(icon: Icons.extension_rounded, value: formatCount(p?.puzzlesSolved ?? 0), label: 'solved'),
                    StatItem(icon: Icons.touch_app_rounded, value: formatCount(p?.totalMoves ?? 0), label: 'moves'),
                    StatItem(icon: Icons.stars_rounded, value: formatCount(p?.score ?? 0), label: 'score'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _play(fresh: false),
                icon: const Icon(Icons.play_arrow_rounded, size: 28),
                label: Text(unfinished == null ? 'Play' : 'Continue puzzle'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF3A2DB0),
                  minimumSize: const Size(0, 60),
                  textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              // Without a puzzle under way, "Play" already starts a new one.
              if (unfinished != null) ...[
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: () => _play(fresh: true),
                  icon: const Icon(Icons.shuffle_rounded),
                  label: const Text('New random puzzle'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _actionsColumn(ThemeData theme) {
    final repo = widget.repo;
    final session = Session.current;
    final banner = _syncBanner(theme);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (session.sessionExpired) ...[
          _Banner(
            icon: Icons.lock_clock_rounded,
            text: 'Your login has expired. Log in again to keep your progress syncing.',
            warm: true,
            onTap: () => _openAuth(signup: false),
          ),
          const SizedBox(height: 14),
        ],
        if (banner != null) ...[banner, const SizedBox(height: 14)],
        _dailyCard(theme),
        if (session.isLoggedIn) ...[const SizedBox(height: 16), _socialCard()],
        if (!session.isLoggedIn) ...[
          const SizedBox(height: 16),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.cloud_sync_rounded, color: theme.colorScheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Guest mode',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Your progress is saved only here. Uninstalling or clearing browser data erases it. A free account keeps it safe everywhere.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () => _openAuth(signup: true),
                        child: const Text('Sign up'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextButton(
                        onPressed: () => _openAuth(signup: false),
                        child: const Text('Log in'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        if (repo.canPlayOffline) ...[
          const SizedBox(height: 16),
          _offlineCard(theme),
        ],
      ],
    );
  }

  /// Shortcuts to the other players, for people with an account.
  Widget _socialCard() {
    Widget link(IconData icon, String title, String detail, VoidCallback onTap) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
          leading: Icon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(detail),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        );
    return SoftCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          link(Icons.emoji_events_rounded, 'Leaderboard', 'See where you rank', _openLeaderboard),
          const Divider(height: 1, indent: 20, endIndent: 20),
          link(
            Icons.group_rounded,
            'Friends',
            'Share your code and compare scores',
            () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const FriendsScreen())),
          ),
        ],
      ),
    );
  }

  Widget _offlineCard(ThemeData theme) {
    final repo = widget.repo;
    final count = repo.offlinePuzzleCount;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.download_for_offline_rounded, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Play offline',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text('$count ready'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Download picture sets before you go somewhere with no signal. Downloading uses internet data.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          if (_downloading) ...[
            LinearProgressIndicator(
              minHeight: 8,
              value: _dlTotal == 0 ? null : _dlDone / _dlTotal,
            ),
            const SizedBox(height: 8),
            Text('Downloading $_dlDone of $_dlTotal…', style: theme.textTheme.bodySmall),
          ] else
            OutlinedButton.icon(
              onPressed: _chooseDownload,
              icon: const Icon(Icons.cloud_download_outlined),
              label: const Text('Download puzzles'),
            ),
        ],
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
    final session = Session.current;
    final initial = session.isLoggedIn ? session.displayName.substring(0, 1).toUpperCase() : null;

    final Widget body;
    if (_error != null) {
      body = RetryMessage(
        message: _error!,
        onRetry: () => Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const SplashScreen()),
        ),
      );
    } else if (widget.repo.player == null) {
      body = const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    } else {
      body = LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760;
          final hero = _heroCard(theme);
          final actions = _actionsColumn(theme);
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: hero),
                const SizedBox(width: 24),
                Expanded(child: actions),
              ],
            );
          }
          return Column(
            children: [hero, const SizedBox(height: 16), actions],
          );
        },
      );
    }

    return Scaffold(
      body: BrandBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, view) {
              // Tablets in portrait get a readable column; wide windows get two columns, centred.
              final wide = view.maxWidth >= 800 && view.maxWidth > view.maxHeight;
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: wide ? 1040 : 560,
                      minHeight: wide ? math.max(0, view.maxHeight - 32) : 0,
                    ),
                    child: Column(
                      // Stretch so the top bar and the content share the same full width.
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: wide ? MainAxisAlignment.spaceBetween : MainAxisAlignment.start,
                      children: [
                        _topBar(theme, initial),
                        const SizedBox(height: 16),
                        body,
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _topBar(ThemeData theme, String? initial) {
    return Row(
      children: [
        const AppLogo(size: 40, glow: false),
        const SizedBox(width: 10),
        // The name gives way first when a long player name or large text needs the room.
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Puzzled',
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 0.3),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Leaderboard',
          onPressed: _openLeaderboard,
          icon: const Icon(Icons.emoji_events_rounded),
        ),
        const SizedBox(width: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 150),
          child: ActionChip(
            tooltip: 'Your account',
            shape: const StadiumBorder(),
            backgroundColor: theme.colorScheme.surface.withValues(alpha: 0.8),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
            avatar: CircleAvatar(
              backgroundColor: theme.colorScheme.primaryContainer,
              child: initial == null
                  ? Icon(Icons.person_outline_rounded, size: 18, color: theme.colorScheme.onPrimaryContainer)
                  : Text(
                      initial,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
            ),
            label: Text(
              initial == null ? 'Guest' : Session.current.displayName,
              overflow: TextOverflow.ellipsis,
            ),
            onPressed: _openAccount,
          ),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text, this.warm = false, this.onTap});

  final IconData icon;
  final String text;
  final bool warm;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = warm ? scheme.tertiaryContainer : scheme.secondaryContainer;
    final fg = warm ? scheme.onTertiaryContainer : scheme.onSecondaryContainer;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: fg),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: TextStyle(color: fg, height: 1.35))),
              if (onTap != null) Icon(Icons.chevron_right_rounded, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

/// Level badge: a progress ring with the level number. Every size is a fraction of
/// [size], and the text is scaled down if it would not fit, so nothing crowds the ring.
class _LevelRing extends StatelessWidget {
  const _LevelRing({required this.size, required this.level, required this.progress});

  final double size;
  final int level;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Without a size of its own the ring shrinks to 36 pixels and the number spills over it.
          SizedBox.square(
            dimension: size * 0.91,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: size * 0.09,
              strokeCap: StrokeCap.round,
              backgroundColor: Colors.white24,
              color: kSun,
            ),
          ),
          Padding(
            padding: EdgeInsets.all(size * 0.2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'LEVEL',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: size * 0.11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                  Text(
                    '$level',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: size * 0.34,
                      fontWeight: FontWeight.w900,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
