import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../models/models.dart';
import '../repository/game_repository.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import 'auth_screen.dart';
import 'friends_screen.dart';
import 'profile_screen.dart';

const _periods = <(String, String)>[
  ('week', 'This week'),
  ('month', 'This month'),
  ('all', 'All time'),
];

/// Top solvers by score. Only account holders are ranked, and only they can see the list.
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  final ApiClient _api = ApiClient();
  String _period = 'week';
  bool _friendsOnly = false;
  Leaderboard? _board;
  String? _error;
  bool _loading = false;
  int _latestRequest = 0; // so a slow answer for an old tab cannot overwrite a newer one

  @override
  void initState() {
    super.initState();
    if (Session.current.isLoggedIn) _load();
  }

  Future<void> _load() async {
    final request = ++_latestRequest;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final board = await _api.leaderboard(period: _period, friendsOnly: _friendsOnly);
      if (!mounted || request != _latestRequest) return;
      setState(() => _board = board);
    } catch (e) {
      if (!mounted || request != _latestRequest) return;
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted && request == _latestRequest) setState(() => _loading = false);
    }
  }

  void _openAuth({required bool signup}) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AuthScreen(startInSignup: signup))).then((_) {
      if (!mounted) return;
      setState(() {});
      if (Session.current.isLoggedIn) _load();
    });
  }

  Widget _signInPrompt(ThemeData theme) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SoftCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(Icons.emoji_events_rounded, size: 56, color: theme.colorScheme.primary),
                const SizedBox(height: 16),
                Text(
                  'Log in to see the leaderboard',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Text(
                  'Only players with an account are ranked. Create a free account to get on the board.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 20),
                FilledButton(onPressed: () => _openAuth(signup: true), child: const Text('Create account')),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => _openAuth(signup: false), child: const Text('Log in')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _yourRank(ThemeData theme, Leaderboard board) {
    final you = board.you;
    final text = you == null
        ? "You haven't scored in this period yet. Solve a puzzle to get on the board."
        : 'You are #${you.rank} with ${formatCount(you.score)} points';
    return SoftCard(
      padding: const EdgeInsets.all(16),
      gradient: you == null ? null : kBrandGradient,
      child: Row(
        children: [
          Icon(Icons.person_pin_circle_rounded, color: you == null ? theme.colorScheme.primary : Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: you == null ? null : Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openProfile(LeaderboardEntry e) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => ProfileScreen(userId: e.isYou ? null : e.userId)),
    );
  }

  Widget _row(ThemeData theme, LeaderboardEntry e) {
    final medal = switch (e.rank) {
      1 => '🥇',
      2 => '🥈',
      3 => '🥉',
      _ => '${e.rank}',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openProfile(e),
          child: Ink(
            decoration: BoxDecoration(
              color: e.isYou ? theme.colorScheme.primaryContainer : theme.colorScheme.surface.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: e.isYou ? theme.colorScheme.primary : theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
                width: e.isYou ? 2 : 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 36,
                    child: Text(
                      medal,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.isYou ? '${e.name} (you)' : e.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${e.solved} solved · ${formatDuration(e.timeMs)} total',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatCount(e.score),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: e.isYou ? theme.colorScheme.onPrimaryContainer : theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(ThemeData theme) {
    final board = _board;
    if (_error != null && board == null) {
      return RetryMessage(message: _error!, onRetry: _load);
    }
    if (board == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _yourRank(theme, board),
        const SizedBox(height: 10),
        Text(
          'Players level on points are ordered by total solve time: the faster total ranks higher.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        if (board.entries.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No scores yet for this period. Be the first!',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
          ),
        for (final e in board.entries) _row(theme, e),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.error)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loggedIn = Session.current.isLoggedIn;

    return BrandScaffold(
      appBar: AppBar(
        title: const Text('Leaderboard'),
        actions: [
          if (loggedIn)
            IconButton(
              tooltip: 'Friends',
              icon: const Icon(Icons.group_rounded),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const FriendsScreen()),
              ).then((_) {
                if (mounted) _load();
              }),
            ),
        ],
      ),
      body: BrandBackground(
        child: SafeArea(
          child: loggedIn
              ? Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: RefreshIndicator(
                      onRefresh: _load,
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                            child: SizedBox(
                              width: double.infinity,
                              child: SegmentedButton<String>(
                                showSelectedIcon: false,
                                segments: [
                                  for (final p in _periods)
                                    ButtonSegment(value: p.$1, label: Text(p.$2, maxLines: 1, softWrap: false)),
                                ],
                                selected: {_period},
                                onSelectionChanged: (choice) {
                                  setState(() {
                                    _period = choice.first;
                                    _board = null;
                                  });
                                  _load();
                                },
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: SizedBox(
                              width: double.infinity,
                              child: SegmentedButton<bool>(
                                showSelectedIcon: false,
                                segments: const [
                                  ButtonSegment(
                                      value: false, label: Text('Everyone'), icon: Icon(Icons.public_rounded)),
                                  ButtonSegment(value: true, label: Text('Friends'), icon: Icon(Icons.group_rounded)),
                                ],
                                selected: {_friendsOnly},
                                onSelectionChanged: (choice) {
                                  setState(() {
                                    _friendsOnly = choice.first;
                                    _board = null;
                                  });
                                  _load();
                                },
                              ),
                            ),
                          ),
                          if (_loading && _board != null) const LinearProgressIndicator(minHeight: 3),
                          Expanded(child: _list(theme)),
                        ],
                      ),
                    ),
                  ),
                )
              : _signInPrompt(theme),
        ),
      ),
    );
  }
}
