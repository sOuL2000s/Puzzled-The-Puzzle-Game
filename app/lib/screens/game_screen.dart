import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../game_rules.dart';
import '../models/models.dart';
import '../repository/game_repository.dart';
import '../services/best_times.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/confetti.dart';
import '../widgets/puzzle_board.dart';
import '../widgets/win_dialog.dart';

const _loadingLines = [
  'Finding a picture worth puzzling over…',
  'Cutting it into pieces…',
  'Giving everything a good shuffle…',
];

/// Asks before a board with moves on it is thrown away. True means go ahead.
Future<bool> confirmLeavePuzzle(BuildContext context, Puzzle puzzle) async {
  final moves = '${puzzle.moves} ${puzzle.moves == 1 ? 'move' : 'moves'}';
  final yes = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Start a different puzzle?'),
      content: Text('You have made $moves on this one. It will be gone for good.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Keep playing')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('New puzzle')),
      ],
    ),
  );
  return yes == true;
}

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.repo, this.startFresh = false, this.daily = false});

  final GameRepository repo;
  final bool startFresh;

  /// Today's challenge: one puzzle a day, needs internet, and the streak is kept.
  final bool daily;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  Puzzle? _puzzle;
  ui.Image? _image;
  Uint8List? _bytes;
  bool _loading = true;
  bool _solved = false; // every tile is home
  bool _finished = false; // solved, and the result is recorded
  bool _paused = false;
  bool _peeking = false;
  bool _hintBusy = false; // a hint or peek is being paid for; the board waits
  String? _saveError; // the result could not be sent; the player can try again
  String? _note; // a short message under the board
  String? _error;
  bool _errorIsOffline = false;
  Timer? _ticker;
  final Stopwatch _watch = Stopwatch();
  final ValueNotifier<int> _shownSeconds = ValueNotifier<int>(0); // redraws the clock only, not the board
  int _baseElapsed = 0;
  int _movesSinceSave = 0;
  int? _hintFrom; // slot of the tile the hint suggests moving
  int? _hintTo; // slot where that tile belongs

  int get _elapsed => _baseElapsed + _watch.elapsedMilliseconds;

  bool get _playing => !_loading && !_paused && !_solved && _error == null && _puzzle != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load(fresh: widget.startFresh);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    final p = _puzzle;
    if (p != null && !_finished && !_loading) {
      // Keep progress when the player leaves the board.
      widget.repo.saveProgress(p.copyWith(elapsedMs: _elapsed)).catchError((_) {});
    }
    _shownSeconds.dispose();
    _image?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The clock should not run while the player can't see the board.
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) _pause();
  }

  void _startClock() {
    _watch.start();
    _ticker?.cancel();
    _shownSeconds.value = _elapsed ~/ 1000;
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) => _shownSeconds.value = _elapsed ~/ 1000);
  }

  void _stopClock() {
    _watch.stop();
    _ticker?.cancel();
    _shownSeconds.value = _elapsed ~/ 1000;
  }

  void _pause() {
    if (!_playing || !mounted) return;
    _stopClock();
    setState(() {
      _paused = true; // a peek stays open under the cover: it has been paid for
    });
    _save();
  }

  void _resume() {
    setState(() => _paused = false);
    _startClock();
  }

  /// Decodes the picture so its shorter side is at most 1200 pixels, which keeps memory in check.
  Future<ui.Image> _decode(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        final scale = math.min(1.0, 1200 / math.min(width, height));
        return ui.TargetImageSize(
          width: math.max(1, (width * scale).round()),
          height: math.max(1, (height * scale).round()),
        );
      },
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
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
      _solved = false;
      _finished = false;
      _paused = false;
      _peeking = false;
      _saveError = null;
      _note = null;
      _hintFrom = null;
      _hintTo = null;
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
      if (!mounted) {
        image.dispose();
        return;
      }

      final old = _image;
      _bytes = bytes;
      _baseElapsed = p.elapsedMs;
      _movesSinceSave = 0;
      setState(() {
        _puzzle = p;
        _image = image;
        _loading = false;
      });
      if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());

      if (isSolved(p.tiles)) {
        // Solved earlier, but the result never reached the server. Finish the job.
        await _complete();
      } else {
        _startClock();
      }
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
    if (p == null || !_playing) return;

    final tiles = List<int>.from(p.tiles);
    final tmp = tiles[a];
    tiles[a] = tiles[b];
    tiles[b] = tmp;

    setState(() {
      _puzzle = p.copyWith(tiles: tiles, moves: p.moves + 1, elapsedMs: _elapsed);
      // The board changed, so the old suggestion no longer applies.
      _hintFrom = null;
      _hintTo = null;
      _note = null;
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

  Future<void> _skip() async {
    final p = _puzzle;
    if (p == null) return;
    if (p.moves > 0 && !await confirmLeavePuzzle(context, p)) return;
    if (mounted) _load(fresh: true);
  }

  /// Offers the two kinds of hint with their prices. Choosing one spends the points.
  Future<void> _chooseHint() async {
    if (!_playing || _hintBusy) return;
    final level = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        Widget option(int level, IconData icon, String title, String detail) => ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
              leading: Icon(icon, color: Theme.of(sheetContext).colorScheme.primary),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(detail),
              trailing: Text(
                '−${hintCost(level)} points',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              onTap: () => Navigator.pop(sheetContext, level),
            );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Need a hint?',
                    style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                option(1, Icons.lightbulb_outline_rounded, 'Nudge', 'Marks a tile that is in the wrong place.'),
                option(
                    2, Icons.tips_and_updates_rounded, 'Show the move', 'Marks the tile and the spot it belongs in.'),
              ],
            ),
          ),
        );
      },
    );
    if (level != null && mounted) await _useHint(level);
  }

  /// Spends the points, then shows the finished picture until the player closes it.
  Future<void> _peek() async {
    final p = _puzzle;
    if (p == null || !_playing || _hintBusy || _peeking) return;
    setState(() {
      _hintBusy = true;
      _note = 'Uncovering the picture…';
    });
    try {
      final result = await widget.repo.peek(p.copyWith(elapsedMs: _elapsed));
      final current = _puzzle;
      if (!mounted || current == null || current.id != p.id) return;
      setState(() {
        _puzzle = current.copyWith(hintsUsed: result.hintsUsed, hintPoints: result.hintPoints);
        _peeking = true;
        _note = '−${result.cost} points. Tap the picture to go back.';
      });
    } catch (e) {
      // Not paid for, so the picture stays hidden.
      if (mounted) setState(() => _note = friendlyError(e));
    } finally {
      if (mounted) setState(() => _hintBusy = false);
    }
  }

  void _closePeek() {
    setState(() {
      _peeking = false;
      _note = null;
    });
  }

  /// Spends the points, then marks the suggested tile (and, at level 2, where it goes).
  Future<void> _useHint(int level) async {
    final p = _puzzle;
    if (p == null || !_playing || _hintBusy) return;
    setState(() {
      _hintBusy = true;
      _peeking = false;
      _note = 'Looking for a good move…';
    });
    try {
      final result = await widget.repo.hint(p.copyWith(elapsedMs: _elapsed), level);
      if (!mounted) return;
      final current = _puzzle;
      setState(() {
        if (current != null && current.id == p.id) {
          _puzzle = current.copyWith(hintsUsed: result.hintsUsed, hintPoints: result.hintPoints);
        }
        // Only mark the board if the player has not moved since asking.
        if (identical(current, p)) {
          _hintFrom = result.fromSlot;
          _hintTo = result.toSlot;
          _note = result.toSlot == null
              ? 'The dashed tile is in the wrong place. −${result.cost} points'
              : 'Move the dashed tile to the dot. −${result.cost} points';
        } else {
          _note = 'Hint used: −${result.cost} points';
        }
      });
    } catch (e) {
      if (mounted) setState(() => _note = friendlyError(e));
    } finally {
      if (mounted) setState(() => _hintBusy = false);
    }
  }

  Future<void> _complete() async {
    _stopClock();
    HapticFeedback.mediumImpact();
    setState(() {
      _solved = true;
      _peeking = false;
      _saveError = null;
      _note = 'Solved!';
    });
    final p = _puzzle!.copyWith(elapsedMs: _elapsed);
    try {
      // Let the player see the finished picture for a moment, even when the server answers at once.
      final results = await Future.wait<Object?>([
        widget.repo.complete(p),
        Future<Object?>.delayed(const Duration(milliseconds: 1300)),
      ]);
      _finished = true;
      BestTime? best;
      try {
        best = await BestTimes.record(p.gridSize, p.elapsedMs);
      } catch (_) {
        // The best time is a nicety. Never hold up the result for it.
      }
      if (!mounted) return;
      final next = await showWinDialog(
        context,
        puzzle: p,
        result: results[0] as CompletionResult,
        picture: _bytes!,
        best: best,
      );
      if (!mounted) return;
      if (next == true) {
        _load(fresh: true);
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted || _finished) return;
      setState(() {
        _saveError = friendlyError(e);
        _note = null;
      });
    }
  }

  // ---- Pieces of the screen ------------------------------------------------

  Widget _stats(Puzzle p) {
    return SoftCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: ValueListenableBuilder<int>(
        valueListenable: _shownSeconds,
        builder: (context, seconds, _) => StatStrip(
          items: [
            StatItem(icon: Icons.touch_app_rounded, value: '${p.moves}', label: p.moves == 1 ? 'move' : 'moves'),
            StatItem(icon: Icons.timer_rounded, value: formatDuration(seconds * 1000), label: 'time'),
            StatItem(
              icon: p.hintsUsed > 0 ? Icons.lightbulb_outline_rounded : Icons.grid_on_rounded,
              value: p.hintsUsed > 0 ? '−${p.hintPoints}' : '${p.gridSize} × ${p.gridSize}',
              label: p.hintsUsed > 0 ? 'help used' : 'grid',
            ),
          ],
        ),
      ),
    );
  }

  /// One line under the board: how to play at the start, then what the last hint meant.
  Widget _status(ThemeData theme, Puzzle p) {
    final text = _note ?? (p.moves == 0 && !_paused ? 'Drag a tile onto another to swap them, or tap two tiles.' : '');
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(40), // two lines, at any text size
      child: Center(
        child: Semantics(
          liveRegion: true,
          child: Text(
            text,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: _note == null ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _credit(ThemeData theme, Attribution a) {
    final url = a.sourceUrl;
    final text = [
      a.title.isEmpty ? 'Photo' : 'Photo: ${a.title}',
      if (a.source.isNotEmpty) a.source,
    ].join(' · ');
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: theme.colorScheme.onSurfaceVariant,
        disabledForegroundColor: theme.colorScheme.onSurfaceVariant,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        textStyle: const TextStyle(fontSize: 12),
      ),
      onPressed: url == null ? null : () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (url != null) ...[
            const SizedBox(width: 4),
            const Icon(Icons.open_in_new_rounded, size: 14),
          ],
        ],
      ),
    );
  }

  /// Peek, Hint and Skip. In a row under the board on tall screens, stacked beside it on wide ones.
  Widget _tools({required bool stacked}) {
    final enabled = _playing;

    if (_saveError != null) {
      final buttons = [
        FilledButton(onPressed: _complete, child: const Text('Try again')),
        OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Home')),
      ];
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "Your result isn't saved yet. $_saveError",
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          if (stacked)
            for (final b in buttons) Padding(padding: const EdgeInsets.only(bottom: 10), child: b)
          else
            Row(children: [Expanded(child: buttons[0]), const SizedBox(width: 10), Expanded(child: buttons[1])]),
        ],
      );
    }

    final tools = [
      _ToolButton(
        icon: _peeking ? Icons.visibility_off_outlined : Icons.image_outlined,
        label: _peeking ? 'Hide' : 'Peek −$kPeekCost',
        tooltip: _peeking ? 'Back to the tiles' : 'See the finished picture for $kPeekCost points',
        stacked: stacked,
        active: _peeking,
        onPressed: !enabled || _hintBusy ? null : (_peeking ? _closePeek : _peek),
      ),
      _ToolButton(
        icon: Icons.lightbulb_outline_rounded,
        label: 'Hint',
        tooltip: 'Spend points on a hint',
        stacked: stacked,
        onPressed: enabled && !_hintBusy ? _chooseHint : null,
      ),
      if (!widget.daily)
        _ToolButton(
          icon: Icons.skip_next_rounded,
          label: 'Skip',
          tooltip: 'Get a different picture',
          stacked: stacked,
          onPressed: enabled && !_hintBusy ? _skip : null,
        ),
    ];
    if (stacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tools.length; i++) ...[if (i > 0) const SizedBox(height: 10), tools[i]],
        ],
      );
    }
    return Row(
      children: [
        for (var i = 0; i < tools.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: tools[i]),
        ],
      ],
    );
  }

  Widget _board(ThemeData theme, Puzzle p, ui.Image image, double side) {
    final frame = side < 420 ? 6.0 : 10.0;
    return SizedBox.square(
      dimension: side,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(12 + frame),
          boxShadow: [
            BoxShadow(color: kViolet.withValues(alpha: 0.24), blurRadius: 36, offset: const Offset(0, 8)),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.all(frame),
          child: Stack(
            fit: StackFit.expand,
            children: [
              PuzzleBoard(
                image: image,
                gridSize: p.gridSize,
                tiles: p.tiles,
                onSwap: _swap,
                hintFrom: _hintFrom,
                hintTo: _hintTo,
                solved: _solved,
                enabled: _playing && !_peeking && !_hintBusy,
              ),
              // Peeking lays the finished picture over the tiles, so the two are easy to compare.
              IgnorePointer(
                ignoring: !_peeking,
                child: AnimatedOpacity(
                  opacity: _peeking ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Semantics(
                    label: 'The finished picture',
                    button: true,
                    excludeSemantics: true,
                    onTap: _closePeek,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _closePeek,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: RawImage(image: image, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
                      ),
                    ),
                  ),
                ),
              ),
              if (_paused) _pausedCover(theme),
            ],
          ),
        ),
      ),
    );
  }

  /// Hides the tiles while the clock is stopped, so a pause can't be used to plan moves.
  Widget _pausedCover(ThemeData theme) {
    return DecoratedBox(
      decoration: BoxDecoration(gradient: kBrandGradient, borderRadius: BorderRadius.circular(12)),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Paused',
                  style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                const Text('The clock is stopped.', style: TextStyle(color: Colors.white)),
                const SizedBox(height: 18),
                FilledButton.icon(
                  autofocus: true,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF3A2DB0),
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                  ),
                  onPressed: _resume,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Resume'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _gameView(ThemeData theme, Puzzle p, ui.Image image) {
    final credit = p.attribution == null ? null : _credit(theme, p.attribution!);

    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final height = box.maxHeight;

        if (width > height && width >= 480) {
          // Wide: the largest square that fits the height, with the controls right beside it.
          final gap = width >= 900 ? 32.0 : 16.0;
          final edge = height < 420 ? 8.0 : 20.0;
          final panel = (width * 0.28).clamp(190.0, 300.0).toDouble();
          final side = math.min(math.min(height - edge * 2, width - panel - gap - edge * 2), 860.0);
          return Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _board(theme, p, image, side),
                SizedBox(width: gap),
                SizedBox(
                  width: panel,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(vertical: edge),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _stats(p),
                        SizedBox(height: height < 420 ? 2 : 8),
                        _status(theme, p),
                        SizedBox(height: height < 420 ? 4 : 10),
                        _tools(stacked: true),
                        if (credit != null) ...[const SizedBox(height: 8), Center(child: credit)],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        // Tall: everything stays on one screen. The board takes whatever the bars above and below leave.
        const edge = 14.0;
        final room = height - MediaQuery.textScalerOf(context).scale(_saveError == null ? 236 : 290);
        final side = math.min(math.min(width - edge * 2, 860.0), math.max(room, 200.0));
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(edge, 4, edge, 12),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: math.max(0, height - 16), maxWidth: math.max(side, 440)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _stats(p),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      children: [
                        _board(theme, p, image, side),
                        const SizedBox(height: 8),
                        _status(theme, p),
                        if (credit != null) credit,
                      ],
                    ),
                  ),
                  _tools(stacked: false),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _errorView(ThemeData theme) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SoftCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  _errorIsOffline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
                  size: 52,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 16),
                Text(_error!, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 20),
                FilledButton(onPressed: () => _load(fresh: false), child: const Text('Try again')),
                if (!widget.daily) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(onPressed: () => _load(fresh: true), child: const Text('Get a new puzzle')),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _loadingView(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(size: 84),
            const SizedBox(height: 30),
            const SizedBox(width: 160, child: LinearProgressIndicator(minHeight: 6)),
            const SizedBox(height: 14),
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(48),
              child: WittyLine(lines: _loadingLines, style: theme.textTheme.bodyMedium),
            ),
          ],
        ),
      ),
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
      body = _loadingView(theme);
    } else {
      body = Stack(
        children: [
          Positioned.fill(child: _gameView(theme, p, image)),
          if (_solved) const Positioned.fill(child: ConfettiBurst()),
        ],
      );
    }

    return BrandScaffold(
      appBar: AppBar(
        toolbarHeight: MediaQuery.sizeOf(context).height < 480 ? 44 : 56,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(widget.daily ? "Today's challenge" : (p == null ? 'Puzzled' : 'Level ${p.level}')),
        ),
        actions: [
          if (_playing) IconButton(tooltip: 'Pause', onPressed: _pause, icon: const Icon(Icons.pause_rounded)),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(child: body),
    );
  }
}

/// A button in the game's toolbar: icon above label in a row, or side by side when stacked.
class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.stacked,
    required this.onPressed,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final bool stacked;
  final bool active;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Text(label, maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14));
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: active ? scheme.primary : scheme.secondaryContainer,
          foregroundColor: active ? scheme.onPrimary : scheme.onSecondaryContainer,
          minimumSize: Size(0, stacked ? 48 : 60),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        ),
        onPressed: onPressed,
        child: stacked
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [Icon(icon, size: 22), const SizedBox(width: 10), text],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [Icon(icon, size: 22), const SizedBox(height: 2), text],
              ),
      ),
    );
  }
}
