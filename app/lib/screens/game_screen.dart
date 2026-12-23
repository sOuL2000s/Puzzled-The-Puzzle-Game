import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../game_rules.dart';
import '../models/models.dart';
import '../repository/game_repository.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/puzzle_board.dart';
import '../widgets/share_card.dart';

const _winLines = [
  'The tiles bow to you.',
  'Clean, crisp, corner-perfect.',
  'Puzzle? More like puzzle-over.',
  'Your future self says thanks.',
];

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.repo, this.startFresh = false, this.daily = false});

  final GameRepository repo;
  final bool startFresh;

  /// Today's challenge: one puzzle a day, needs internet, and the streak is kept.
  final bool daily;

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
  final GlobalKey _shareKey = GlobalKey(); // the win card, captured when shared
  int? _hintFrom; // slot of the tile the hint suggests moving
  int? _hintTo; // slot where that tile belongs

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
      // Keep progress when the player leaves the board.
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
      final Puzzle p;
      if (widget.daily) {
        p = await widget.repo.dailyPuzzle();
      } else {
        final resumed = fresh ? null : await widget.repo.resumePuzzle();
        p = resumed ?? await widget.repo.newPuzzle();
      }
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
    // The board changed, so the old suggestion no longer applies.
    setState(() {
      _hintFrom = null;
      _hintTo = null;
    });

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

  /// Asks before spending points, then marks the suggested tile (and, at level 2, where it goes).
  Future<void> _useHint(int level) async {
    final p = _puzzle;
    if (p == null || _finished) return;
    final cost = hintCost(level);

    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Text('💡', style: TextStyle(fontSize: 40)),
        title: Text(level == 1 ? 'Nudge?' : 'Show the move?', textAlign: TextAlign.center),
        content: Text(
          level == 1
              ? 'It costs $cost points. One tile that is out of place will be marked. '
                  'You still work out where it goes.'
              : 'It costs $cost points. One tile that is out of place will be marked, '
                  'along with the spot it belongs in.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Yes, hint')),
        ],
      ),
    );
    if (yes != true || !mounted) return;

    try {
      final result = await widget.repo.hint(p.copyWith(elapsedMs: _elapsed), level);
      if (!mounted) return;
      final current = _puzzle;
      setState(() {
        if (current != null) {
          _puzzle = current.copyWith(hintsUsed: result.hintsUsed, hintPoints: result.hintPoints);
        }
        // Only mark the board if the player has not moved since asking.
        if (identical(current, p)) {
          _hintFrom = result.fromSlot;
          _hintTo = result.toSlot;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Hint used: −${result.cost} points. Score ${result.score}.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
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
      final next = await _showWin(result, p);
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

  /// One line of the score breakdown: a label and the points, with a sign.
  Widget _breakdownRow(ThemeData theme, String label, int points, {bool bold = false}) {
    final style = (bold ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium)?.copyWith(
      fontWeight: bold ? FontWeight.w900 : FontWeight.w600,
    );
    final sign = points > 0 ? '+' : (points < 0 ? '−' : '');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text('$sign${points.abs()}', style: style),
        ],
      ),
    );
  }

  Widget _credit(ThemeData theme, Attribution a) {
    final url = a.sourceUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          a.title.isEmpty ? 'Photo' : 'Photo: ${a.title}',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        if (url != null)
          TextButton.icon(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 32),
              alignment: Alignment.centerLeft,
            ),
            onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: Text(a.source.isEmpty ? 'View the source' : 'View on ${a.source}'),
          ),
      ],
    );
  }

  /// Captures the win card and opens the share sheet with it as a PNG.
  Future<void> _shareResult() async {
    final boundary = _shareKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    try {
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return;
      final file = XFile.fromData(
        data.buffer.asUint8List(),
        mimeType: 'image/png',
        name: 'puzzled-solve.png',
      );
      await SharePlus.instance.share(
        ShareParams(files: [file], text: 'I solved a Puzzled picture. Can you beat my time?'),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't share the card on this device.")),
      );
    }
  }

  Future<bool?> _showWin(CompletionResult r, Puzzle p) {
    final String? saveNote;
    if (!r.pendingSync) {
      saveNote = null;
    } else if (r.online) {
      saveNote = 'Saving to your account…';
    } else {
      saveNote = 'Saved on this phone. Connect to the internet to save this score permanently.';
    }
    final levelUp = r.levelsGained > 0;
    final quip = _winLines[r.player.puzzlesSolved % _winLines.length];
    final theme = Theme.of(context);
    // The breakdown: the base reward for the board size, the speed bonus, then the hint costs.
    final base = p.gridSize * p.gridSize * 10;
    final speed = r.xpAwarded - base;
    final net = r.xpAwarded - p.hintPoints;

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: Text(levelUp ? '🆙' : '🎉', style: const TextStyle(fontSize: 48)),
        title: Text(
          levelUp ? 'Level up! Level ${r.player.level}' : 'Puzzle solved!',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_bytes != null) ...[
              RepaintBoundary(
                key: _shareKey,
                child: ShareCard(
                  picture: _bytes!,
                  gridSize: p.gridSize,
                  elapsedMs: p.elapsedMs,
                  moves: p.moves,
                  points: r.xpAwarded - p.hintPoints,
                  attribution: p.attribution,
                ),
              ),
              const SizedBox(height: 14),
            ],
            Text(quip, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            Text(
              '+${r.xpAwarded} XP',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, color: kViolet),
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              minHeight: 10,
              value: r.player.nextLevelXp == 0 ? 0.0 : r.player.xp / r.player.nextLevelXp,
            ),
            const SizedBox(height: 6),
            Text(
              '${r.player.xp} / ${r.player.nextLevelXp} XP to level ${r.player.level + 1}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            _breakdownRow(theme, 'Solved', base),
            _breakdownRow(theme, 'Speed bonus', speed),
            if (p.hintsUsed > 0) _breakdownRow(theme, 'Hints (${p.hintsUsed})', -p.hintPoints),
            const Divider(height: 18),
            _breakdownRow(theme, 'Score change', net, bold: true),
            if (saveNote != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (r.online ? kMint : kSun).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(saveNote, style: theme.textTheme.bodySmall),
              ),
            ],
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _shareResult,
            icon: const Icon(Icons.share_rounded),
            label: const Text('Share'),
          ),
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Home')),
          if (!p.isDaily)
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Next puzzle'),
            ),
        ],
      ),
    );
  }

  void _showReference() {
    final bytes = _bytes;
    if (bytes == null) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: InteractiveViewer(
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close')),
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

  Widget _chip(IconData icon, String text) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _errorView(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: SoftCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _errorIsOffline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(_error!, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 20),
              FilledButton(onPressed: () => _load(fresh: false), child: const Text('Retry')),
              if (!widget.daily) ...[
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => _load(fresh: true), child: const Text('Get a new puzzle')),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Soft violet glow behind the board so it stands out from the background.
  Widget _glow(Widget child) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: kViolet.withValues(alpha: 0.22),
            blurRadius: 42,
            spreadRadius: 2,
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _boardView(Puzzle p, ui.Image image) {
    Widget controls({required bool compact}) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: compact ? WrapAlignment.center : WrapAlignment.start,
            children: [
              _chip(Icons.touch_app_rounded, '${p.moves} moves'),
              _chip(Icons.timer_rounded, _formatTime(_elapsed)),
              _chip(Icons.grid_on_rounded, '${p.gridSize} × ${p.gridSize}'),
              if (p.hintsUsed > 0) _chip(Icons.lightbulb_outline_rounded, '${p.hintsUsed} hint${p.hintsUsed == 1 ? '' : 's'}'),
            ],
          ),
          const SizedBox(height: 18),
          FilledButton.tonalIcon(
            onPressed: _showReference,
            icon: const Icon(Icons.image_outlined),
            label: const Text('Peek at the picture'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _useHint(1),
            icon: const Icon(Icons.lightbulb_outline_rounded),
            label: Text('Nudge (−${hintCost(1)} points)'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _useHint(2),
            icon: const Icon(Icons.tips_and_updates_rounded),
            label: Text('Show the move (−${hintCost(2)} points)'),
          ),
          if (!widget.daily) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _load(fresh: true),
              icon: const Icon(Icons.skip_next_rounded),
              label: const Text('Skip this picture'),
            ),
          ],
          if (p.attribution != null) ...[
            const SizedBox(height: 18),
            _credit(Theme.of(context), p.attribution!),
          ],
        ],
      );
    }

    Widget board(double side) {
      return SizedBox(
        width: side,
        height: side,
        child: _glow(
          SoftCard(
            padding: const EdgeInsets.all(12),
            child: PuzzleBoard(
              image: image,
              gridSize: p.gridSize,
              tiles: p.tiles,
              onSwap: _swap,
              hintFrom: _hintFrom,
              hintTo: _hintTo,
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640 && constraints.maxHeight >= 360;
        if (wide) {
          // Side by side. The board is the largest square that fits both
          // width and height, so it is never cut off.
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final side = math.min(box.maxWidth, box.maxHeight);
                      return Center(child: board(side));
                    },
                  ),
                ),
                const SizedBox(width: 24),
                SizedBox(
                  width: 240,
                  child: SingleChildScrollView(child: controls(compact: false)),
                ),
              ],
            ),
          );
        }

        // Narrow screens: the board is full width and the controls sit below it.
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            children: [
              _glow(
                SoftCard(
                  padding: const EdgeInsets.all(10),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: PuzzleBoard(
                      image: image,
                      gridSize: p.gridSize,
                      tiles: p.tiles,
                      onSwap: _swap,
                      hintFrom: _hintFrom,
                      hintTo: _hintTo,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              controls(compact: true),
            ],
          ),
        );
      },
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

    return BrandScaffold(
      appBar: AppBar(
        title: Text(widget.daily ? "Today's challenge" : 'Puzzled'),
        actions: [
          if (p != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [kViolet, kCoral]),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Lv ${p.level}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(child: body),
    );
  }
}
