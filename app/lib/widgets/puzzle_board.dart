import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Draws an n x n puzzle. Tap a tile to select it, tap a second tile to swap.
/// [hintFrom] outlines the suggested tile to move; [hintTo], when set, shows where it goes.
class PuzzleBoard extends StatefulWidget {
  const PuzzleBoard({
    super.key,
    required this.image,
    required this.gridSize,
    required this.tiles,
    required this.onSwap,
    this.hintFrom,
    this.hintTo,
  });

  final ui.Image image;
  final int gridSize;
  final List<int> tiles;
  final void Function(int slotA, int slotB) onSwap;
  final int? hintFrom;
  final int? hintTo;

  @override
  State<PuzzleBoard> createState() => _PuzzleBoardState();
}

class _PuzzleBoardState extends State<PuzzleBoard> {
  int? _selected;

  void _onTap(Offset local, Size size) {
    final n = widget.gridSize;
    final cell = size.width / n;
    final col = (local.dx / cell).floor().clamp(0, n - 1);
    final row = (local.dy / cell).floor().clamp(0, n - 1);
    final slot = row * n + col;

    if (_selected == null) {
      setState(() => _selected = slot);
    } else if (_selected == slot) {
      setState(() => _selected = null);
    } else {
      final a = _selected!;
      setState(() => _selected = null);
      widget.onSwap(a, slot);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _onTap(d.localPosition, size),
            child: CustomPaint(
              size: size,
              painter: _BoardPainter(
                image: widget.image,
                n: widget.gridSize,
                tiles: widget.tiles,
                selected: _selected,
                lineColor: Theme.of(context).colorScheme.surface,
                highlight: Theme.of(context).colorScheme.primary,
                hintFrom: widget.hintFrom,
                hintTo: widget.hintTo,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter({
    required this.image,
    required this.n,
    required this.tiles,
    required this.selected,
    required this.lineColor,
    required this.highlight,
    required this.hintFrom,
    required this.hintTo,
  });

  final ui.Image image;
  final int n;
  final List<int> tiles;
  final int? selected;
  final Color lineColor;
  final Color highlight;
  final int? hintFrom;
  final int? hintTo;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / n;

    // Centre-crop the source image to a square so pieces are not stretched.
    final side = math.min(image.width, image.height).toDouble();
    final pieceSize = side / n;
    final ox = (image.width - side) / 2;
    final oy = (image.height - side) / 2;

    final paint = Paint()..filterQuality = FilterQuality.medium;

    for (var slot = 0; slot < n * n; slot++) {
      final piece = tiles[slot];
      final pr = piece ~/ n;
      final pc = piece % n;
      final src = Rect.fromLTWH(ox + pc * pieceSize, oy + pr * pieceSize, pieceSize, pieceSize);

      final sr = slot ~/ n;
      final sc = slot % n;
      final dst = Rect.fromLTWH(sc * cell, sr * cell, cell, cell);
      canvas.drawImageRect(image, src, dst, paint);
    }

    final line = Paint()
      ..color = lineColor.withValues(alpha: 0.9)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (var i = 0; i <= n; i++) {
      canvas.drawLine(Offset(i * cell, 0), Offset(i * cell, size.height), line);
      canvas.drawLine(Offset(0, i * cell), Offset(size.width, i * cell), line);
    }

    if (selected != null) {
      _outline(canvas, cell, selected!, highlight);
    }
    // The hint. Shape as well as colour, so it reads for colour-blind players:
    // the tile to move has a dashed outline; where it belongs has a solid outline and a centre dot.
    if (hintFrom != null) _dashedOutline(canvas, cell, hintFrom!, kSun);
    if (hintTo != null) {
      _outline(canvas, cell, hintTo!, kMint);
      final r = _cellRect(cell, hintTo!).center;
      canvas.drawCircle(r, cell * 0.08, Paint()..color = kMint);
    }
  }

  Rect _cellRect(double cell, int slot) {
    final sr = slot ~/ n;
    final sc = slot % n;
    return Rect.fromLTWH(sc * cell, sr * cell, cell, cell).deflate(3);
  }

  void _outline(Canvas canvas, double cell, int slot, Color color) {
    canvas.drawRect(
      _cellRect(cell, slot),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
  }

  void _dashedOutline(Canvas canvas, double cell, int slot, Color color) {
    final rect = _cellRect(cell, slot);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    final corners = [rect.topLeft, rect.topRight, rect.bottomRight, rect.bottomLeft, rect.topLeft];
    const dash = 9.0;
    const gap = 6.0;
    for (var i = 0; i < 4; i++) {
      final a = corners[i];
      final b = corners[i + 1];
      final length = (b - a).distance;
      final dir = (b - a) / length;
      var along = 0.0;
      while (along < length) {
        final end = math.min(along + dash, length);
        canvas.drawLine(a + dir * along, a + dir * end, paint);
        along += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BoardPainter old) =>
      !identical(old.tiles, tiles) ||
      old.selected != selected ||
      !identical(old.image, image) ||
      old.n != n ||
      old.hintFrom != hintFrom ||
      old.hintTo != hintTo;
}
