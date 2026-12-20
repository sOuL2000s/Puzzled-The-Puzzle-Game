import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../game_rules.dart';
import '../models/models.dart';
import '../repository/game_repository.dart';
import '../widgets/puzzle_board.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.repo, this.startFresh = false});

  final GameRepository repo;
  final bool startFresh;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  Puzzle? _puzzle;
  ui.Image? _image;
  Uint8List? _bytes;
  bool _loading = true;
  bool _finished = false;
  String? _error;
  bool _errorIsOffline = false;
  Timer? _ticker;
  final Stopwatch _watch = Stopwatch();
  int _baseElapsed = 0;
  int _movesSinceSave = 0;

  int get _elapsed => _baseElapsed + _watch.elapsedMilliseconds;

  @override
  void initState() {
    super.initState();
    _load(fresh: widget.startFresh);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    final p = _puzzle;
    if (p != null && !_finished) {
      // Keep progress when the player leaves.
      widget.repo.saveProgress(p.copyWith(elapsedMs: _elapsed)).catchError((_) {});
    }
    super.dispose();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1200);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  Future<void> _load({required bool fresh}) async {
    _ticker?.cancel();
    _watch
      ..stop()
      ..reset();
    setState(() {
      _loading = true;
      _error = null;
      _errorIsOffline = false;
      _finished = false;
    });
    try {
      Puzzle? p = fresh ? null : await widget.repo.resumePuzzle();
      p ??= await widget.repo.newPuzzle();
      final bytes = await widget.repo.imageBytes(p);
      final image = await _decode(bytes);
      if (!mounted) return;

      _bytes = bytes;
      _baseElapsed = p.elapsedMs;
      _movesSinceSave = 0;
      _watch.start();
      _startTicker();
      setState(() {
        _puzzle = p;
        _image = image;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _errorIsOffline = e is GameException && e.needsInternet;
        _loading = false;
      });
    }
  }

  void _swap(int a, int b) {
    final p = _puzzle;
    if (p == null || _finished) return;

    final tiles = List<int>.from(p.tiles);
    final tmp = tiles[a];
    tiles[a] = tiles[b];
    tiles[b] = tmp;

    _puzzle = p.copyWith(tiles: tiles, moves: p.moves + 1, elapsedMs: _elapsed);
    setState(() {});

    if (isSolved(tiles)) {
      _complete();
    } else {
      _movesSinceSave++;
      if (_movesSinceSave >= 5) _save();
    }
  }

  Future<void> _save() async {
    final p = _puzzle;
    if (p == null) return;
    _movesSinceSave = 0;
    try {
      await widget.repo.saveProgress(p.copyWith(elapsedMs: _elapsed));
    } catch (_) {
      // Saving progress is best-effort; the next save will try again.
    }
  }

  Future<void> _complete() async {
    _finished = true;
    _watch.stop();
    _ticker?.cancel();
    final p = _puzzle!.copyWith(elapsedMs: _elapsed);
    try {
      final result = await widget.repo.complete(p);
      if (!mounted) return;
      final next = await _showWin(result);
      if (!mounted) return;
      if (next == true) {
        _load(fresh: true);
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      _finished = false;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save result: ${friendlyError(e)}')),
      );
      _watch.start();
      _startTicker();
      setState(() {});
    }
  }

  Future<bool?> _showWin(CompletionResult r) {
    final String? saveNote;
    if (!r.pendingSync) {
      saveNote = null;
    } else if (r.online) {
      saveNote = 'Saving to your account…';
    } else {
      saveNote = 'Saved on this phone. Connect to the internet to save this score permanently.';
    }

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(r.levelsGained > 0 ? 'Level up!' : 'Puzzle solved!'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '+${r.xpAwarded} XP\n'
              'Level ${r.player.level} (${r.player.xp} / ${r.player.nextLevelXp} XP)',
            ),
            if (saveNote != null) ...[
              const SizedBox(height: 12),
              Text(saveNote, style: Theme.of(ctx).textTheme.bodySmall),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Home')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Next puzzle')),
        ],
      ),
    );
  }

  void _showReference() {
    final bytes = _bytes;
    if (bytes == null) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Image.memory(bytes, fit: BoxFit.contain)),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      ),
    );
  }

  String _formatTime(int ms) {
    final s = ms ~/ 1000;
    final m = s ~/ 60;
    return '${m.toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  Widget _errorView(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _errorIsOffline ? Icons.wifi_off : Icons.error_outline,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton(onPressed: () => _load(fresh: false), child: const Text('Retry')),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => _load(fresh: true), child: const Text('Get a new puzzle')),
          ],
        ),
      ),
    );
  }

  Widget _boardView(Puzzle p, ui.Image image) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Moves: ${p.moves}'),
              Text(_formatTime(_elapsed)),
            ],
          ),
        ),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: PuzzleBoard(
                image: image,
                gridSize: p.gridSize,
                tiles: p.tiles,
                onSwap: _swap,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _load(fresh: true),
                  icon: const Icon(Icons.skip_next),
                  label: const Text('Skip'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showReference,
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Reference'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = _puzzle;
    final image = _image;

    final Widget body;
    if (_error != null) {
      body = _errorView(theme);
    } else if (_loading || p == null || image == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = _boardView(p, image);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Puzzled'),
        actions: [
          if (p != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text('Lv ${p.level} · ${p.gridSize}x${p.gridSize}'),
              ),
            ),
        ],
      ),
      body: body,
    );
  }
}
