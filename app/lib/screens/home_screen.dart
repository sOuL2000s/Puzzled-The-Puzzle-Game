import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../models/models.dart';
import '../player_id.dart';
import 'game_screen.dart';
import 'splash_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  ApiClient? _api;
  Player? _player;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final id = await loadOrCreatePlayerId();
      _api = ApiClient(id);
      await _refresh();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _refresh() async {
    try {
      final p = await _api!.me();
      if (mounted) {
        setState(() {
          _player = p;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not reach the server.\n$e');
    }
  }

  Future<void> _play({required bool fresh}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => GameScreen(api: _api!, startFresh: fresh)),
    );
    _refresh();
  }

  void _reconnect() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const SplashScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = _player;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Puzzled',
                    style: theme.textTheme.displayMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Text('Every puzzle is a new picture.', style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 32),
                  if (_error != null) ...[
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _reconnect,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reconnect'),
                    ),
                  ] else if (p == null)
                    const CircularProgressIndicator()
                  else
                    Card(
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
                    ),
                  const SizedBox(height: 32),
                  if (p != null) ...[
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => _play(fresh: false),
                        child: const Padding(
                          padding: EdgeInsets.all(14),
                          child: Text('Continue / Play'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => _play(fresh: true),
                        child: const Padding(
                          padding: EdgeInsets.all(14),
                          child: Text('New random puzzle'),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
