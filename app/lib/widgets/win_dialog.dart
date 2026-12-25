import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../game_rules.dart';
import '../models/models.dart';
import '../services/best_times.dart';
import '../theme.dart';
import 'share_card.dart';

const _winLines = [
  'The tiles bow to you.',
  'Clean, crisp, corner-perfect.',
  'Puzzle? More like puzzle-over.',
  'Your future self says thanks.',
];

/// Shows the result of a finished puzzle. Returns true when the player wants another one.
Future<bool?> showWinDialog(
  BuildContext context, {
  required Puzzle puzzle,
  required CompletionResult result,
  required Uint8List picture,
  BestTime? best,
}) {
  return showGeneralDialog<bool>(
    context: context,
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (context, _, __) => WinDialog(puzzle: puzzle, result: result, picture: picture, best: best),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.92, end: 1).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
        ),
        child: child,
      ),
    ),
  );
}

/// The result card: picture, time, XP and points. The details scroll when the screen is short, and
/// the buttons always stay in view below them.
class WinDialog extends StatefulWidget {
  const WinDialog({super.key, required this.puzzle, required this.result, required this.picture, this.best});

  final Puzzle puzzle;
  final CompletionResult result;
  final Uint8List picture;
  final BestTime? best;

  @override
  State<WinDialog> createState() => _WinDialogState();
}

class _WinDialogState extends State<WinDialog> {
  final GlobalKey _shareKey = GlobalKey();
  bool _sharing = false;
  String? _shareProblem;

  /// Captures the result card and opens the share sheet with it as a PNG.
  Future<void> _share() async {
    final boundary = _shareKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    setState(() {
      _sharing = true;
      _shareProblem = null;
    });
    try {
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw StateError('The card could not be drawn.');
      final file = XFile.fromData(
        data.buffer.asUint8List(),
        mimeType: 'image/png',
        name: 'puzzled-solve.png',
      );
      await SharePlus.instance.share(
        ShareParams(files: [file], text: 'I solved a Puzzled picture. Can you beat my time?'),
      );
    } catch (_) {
      if (mounted) setState(() => _shareProblem = "Couldn't share the card on this device.");
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Widget _row(ThemeData theme, String label, int points, {bool bold = false}) {
    final style = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: bold ? FontWeight.w900 : FontWeight.w600,
      fontSize: bold ? 16 : 14,
    );
    final sign = points > 0 ? '+' : (points < 0 ? '−' : '');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text('$sign${formatCount(points.abs())}', style: style),
        ],
      ),
    );
  }

  Widget _note(ThemeData theme, IconData icon, String text, Color tint) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.onSurface),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }

  Widget _card() {
    final p = widget.puzzle;
    return RepaintBoundary(
      key: _shareKey,
      // A picture to share, so it keeps one look whatever the text size.
      child: MediaQuery.withNoTextScaling(
        child: ShareCard(
          picture: widget.picture,
          gridSize: p.gridSize,
          elapsedMs: p.elapsedMs,
          moves: p.moves,
          points: widget.result.xpAwarded - p.hintPoints,
          attribution: p.attribution,
        ),
      ),
    );
  }

  Widget _heading(ThemeData theme) {
    final r = widget.result;
    final levelUp = r.levelsGained > 0;
    final nextGrid = gridSizeForLevel(r.player.level);
    final bigger = levelUp && nextGrid > gridSizeForLevel(r.player.level - r.levelsGained);
    return Column(
      children: [
        Text(
          levelUp ? 'You reached level ${r.player.level}!' : 'Puzzle solved!',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 2),
        Text(
          bigger ? 'New puzzles are now $nextGrid × $nextGrid.' : _winLines[r.player.puzzlesSolved % _winLines.length],
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _details(ThemeData theme) {
    final r = widget.result;
    final p = widget.puzzle;
    final best = widget.best;
    // The breakdown: the base reward for the board size, the speed bonus, then the hint costs.
    final base = p.gridSize * p.gridSize * 10;
    final speed = r.xpAwarded - base;
    final progress = r.player.nextLevelXp == 0 ? 0.0 : r.player.xp / r.player.nextLevelXp;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '+${r.xpAwarded} XP',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${r.player.xp} / ${r.player.nextLevelXp} to level ${r.player.level + 1}',
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: progress.clamp(0.0, 1.0).toDouble()),
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) => LinearProgressIndicator(minHeight: 10, value: value),
        ),
        const SizedBox(height: 14),
        _row(theme, 'Solved ${p.gridSize} × ${p.gridSize}', base),
        _row(theme, 'Speed bonus', speed),
        if (p.hintsUsed > 0) _row(theme, 'Hints and peeks (${p.hintsUsed})', -p.hintPoints),
        const Divider(height: 14),
        _row(theme, 'Score change', r.xpAwarded - p.hintPoints, bold: true),
        if (best != null)
          _note(
            theme,
            best.beaten ? Icons.emoji_events_rounded : Icons.timer_rounded,
            best.beaten
                ? 'New best time for ${p.gridSize} × ${p.gridSize}!'
                : 'Your best ${p.gridSize} × ${p.gridSize} time: ${formatDuration(best.bestMs)}',
            best.beaten ? kSun : kViolet,
          ),
        if (r.pendingSync)
          _note(
            theme,
            r.online ? Icons.cloud_upload_rounded : Icons.cloud_off_rounded,
            r.online
                ? 'Saving to your account…'
                : 'Saved on this phone. Connect to the internet to save this score permanently.',
            r.online ? kMint : kSun,
          ),
        if (_shareProblem != null) _note(theme, Icons.error_outline_rounded, _shareProblem!, kCoral),
      ],
    );
  }

  Widget _buttons(ThemeData theme) {
    final home = OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Home'));
    return Row(
      children: [
        IconButton.filledTonal(
          tooltip: 'Share',
          style: IconButton.styleFrom(
            minimumSize: const Size(52, 52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          onPressed: _sharing ? null : _share,
          icon: const Icon(Icons.share_rounded),
        ),
        const SizedBox(width: 8),
        if (widget.puzzle.isDaily)
          Expanded(child: FilledButton(onPressed: () => Navigator.pop(context, false), child: const Text('Done')))
        else ...[
          home,
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, true),
              child: Text(MediaQuery.sizeOf(context).width < 380 ? 'Next' : 'Next puzzle', maxLines: 1),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screen = MediaQuery.sizeOf(context);
    // Wide but short (a phone on its side, a small laptop window): picture on the left, details beside it.
    final sideBySide = screen.width >= 620 && screen.height < 760;

    final Widget body;
    if (sideBySide) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: screen.width < 700 ? 200 : 260,
            child: FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: 300, child: _card())),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [_heading(theme), const SizedBox(height: 12), _details(theme)],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _buttons(theme),
              ],
            ),
          ),
        ],
      );
    } else {
      // On short phones the picture gets smaller first, before anything has to scroll.
      final cardWidth = (screen.height - 580).clamp(200.0, 320.0).toDouble();
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _heading(theme),
                  const SizedBox(height: 12),
                  Center(child: SizedBox(width: cardWidth, child: _card())),
                  const SizedBox(height: 14),
                  _details(theme),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          _buttons(theme),
        ],
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, false); // the phone's back button goes home
      },
      child: Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: sideBySide ? 680 : 400),
          child: Padding(padding: const EdgeInsets.all(20), child: body),
        ),
      ),
    );
  }
}
