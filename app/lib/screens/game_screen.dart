import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../api/api_client.dart';
import '../models/models.dart';
import '../widgets/puzzle_board.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.api, this.startFresh = false});

  final ApiClient api;
  final bool startFresh;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  Puzzle? _puzzle;
  ui.Image? _image;
  bool _loading = true;
  bool _finished = false;
  String? _error;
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
    if (_puzzle != null && !_finished) _save(); // keep progress when leaving
    super.dispose();
  }

  Future<ui.Image> _fetchImage(String url) async {
    final res = await http.get(Uri.parse(url));
    if (res.statusCode != 200) throw Exception('Image download failed (${res.statusCode})');
    final codec = await ui.instantiateImageCodec(res.bodyBytes, targetWidth: 1200);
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
      _finished = false;
    });
    try {
      Puzzle? p = fresh ? null : await widget.api.currentPuzzle();
      p ??= await widget.api.newPuzzle();
      final img = await _fetchImage(p.imageUrl);
      if (!mounted) return;

      _baseElapsed = p.elapsedMs;
      _movesSinceSave = 0;
      _watch.start();
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
      setState(() {
        _puzzle = p;
        _image = img;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  bool _isSolved(List<int> t) {
    for (var i = 0; i < t.length; i++) {
      if (t[i] != i) return false;
    }
    return true;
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

    if (_isSolved(tiles)) {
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
      await widget.api.saveProgress(p.id, p.copyWith(elapsedMs: _elapsed));
    } catch (_) {
      // Autosave is best-effort; the next save will retry.
    }
  }

  Future<void> _complete() async {
    _finished = true;
    _watch.stop();
    _ticker?.cancel();
    final p = _puzzle!;
    try {
      final r = await widget.api.complete(p.id, p.copyWith(elapsedMs: _elapsed));
      if (!mounted) return;
      final next = await _showWin(r);
      if (!mounted) return;
      if (next == true) {
        _load(fresh: true);
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      _finished = false;
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save result: $e')));
        setState(() {});
      }
    }
  }

  Future<bool?> _showWin(CompletionResult r) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(r.levelsGained > 0 ? 'Level up!' : 'Puzzle solved!'),
        content: Text(
          '+${r.xpAwarded} XP\n'
          'Level ${r.player.level} (${r.player.xp} / ${r.player.nextLevelXp} XP)',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Home')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Next puzzle')),
        ],
      ),
    );
  }

  void _showReference() {
    final p = _puzzle;
    if (p == null) return;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Image.network(p.imageUrl, fit: BoxFit.contain)),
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

  @override
  Widget build(BuildContext context) {
    final p = _puzzle;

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
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          FilledButton(onPressed: () => _load(fresh: false), child: const Text('Retry')),
                        ],
                      ),
                    ),
                  )
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Moves: ${p!.moves}'),
                            Text(_formatTime(_elapsed)),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: PuzzleBoard(
                              image: _image!,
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
                  ),
    );
  }
}
