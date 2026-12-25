import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Draws an n x n puzzle and handles every way of moving a tile:
/// drag it onto another, tap one tile then another, or use the arrow keys and Enter.
///
/// [hintFrom] outlines the suggested tile to move; [hintTo], when set, shows where it goes.
/// When [solved] turns true the gaps close and the tiles become one picture.
class PuzzleBoard extends StatefulWidget {
  const PuzzleBoard({
    super.key,
    required this.image,
    required this.gridSize,
    required this.tiles,
    required this.onSwap,
    this.hintFrom,
    this.hintTo,
    this.solved = false,
    this.enabled = true,
  });

  final ui.Image image;
  final int gridSize;
  final List<int> tiles;
  final void Function(int slotA, int slotB) onSwap;
  final int? hintFrom;
  final int? hintTo;
  final bool solved;

  /// False while the board should ignore input (paused, or showing the finished picture).
  final bool enabled;

  @override
  State<PuzzleBoard> createState() => _PuzzleBoardState();
}

class _PuzzleBoardState extends State<PuzzleBoard> with TickerProviderStateMixin {
  // Tiles gliding to their slot. Each entry is a slot and where its tile set off from, in cells.
  late final AnimationController _glide = AnimationController(vsync: this, duration: const Duration(milliseconds: 240));
  Map<int, Offset> _glideFrom = const {};

  // Closes the gaps when the picture is finished.
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
    value: widget.solved ? 1 : 0,
  );

  final FocusNode _focus = FocusNode(debugLabel: 'puzzle board');

  double _side = 1; // board width in pixels, from the last layout
  int? _selected;
  int? _hovered;
  int? _dragSlot;
  Offset _grab = Offset.zero; // from the dragged tile's corner to the pointer
  Offset _pointer = Offset.zero;
  int _cursor = 0; // keyboard position
  bool _keyboard = false; // show the cursor only once the keyboard is in use

  int get _n => widget.gridSize;
  double get _cell => _side / _n;
  bool get _active => widget.enabled && !widget.solved;

  @override
  void didUpdateWidget(PuzzleBoard old) {
    super.didUpdateWidget(old);
    if (widget.solved != old.solved) {
      if (!widget.solved) {
        _reveal.value = 0;
      } else if (MediaQuery.disableAnimationsOf(context)) {
        _reveal.value = 1;
      } else {
        _reveal.forward(from: 0);
      }
    }
    if (old.gridSize != widget.gridSize || !identical(old.image, widget.image)) {
      _cursor = 0;
      _glideFrom = const {};
      _clearInput();
    }
    if (!_active) _clearInput();
  }

  @override
  void dispose() {
    _glide.dispose();
    _reveal.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _clearInput() {
    _selected = null;
    _hovered = null;
    _dragSlot = null;
  }

  Offset _slotOffset(int slot) => Offset((slot % _n).toDouble(), (slot ~/ _n).toDouble());

  /// The slot under a point, or null when the point is off the board.
  int? _slotAt(Offset local) {
    if (local.dx < 0 || local.dy < 0 || local.dx >= _side || local.dy >= _side) return null;
    return (local.dy ~/ _cell) * _n + (local.dx ~/ _cell);
  }

  void _startGlide(Map<int, Offset> from) {
    _glideFrom = from;
    if (MediaQuery.disableAnimationsOf(context)) {
      _glide.value = 1;
    } else {
      _glide.forward(from: 0);
    }
  }

  /// Swaps two slots. [droppedAt] is where the tile from [a] was let go, in cells, when it was dragged.
  void _swap(int a, int b, {Offset? droppedAt}) {
    HapticFeedback.lightImpact();
    _startGlide({b: droppedAt ?? _slotOffset(a), a: _slotOffset(b)});
    widget.onSwap(a, b);
  }

  /// A tap, a key press or a screen reader action on a slot.
  void _activate(int slot) {
    if (!_active) return;
    final first = _selected;
    setState(() => _selected = first == null ? slot : null);
    if (first == null) {
      HapticFeedback.selectionClick();
    } else if (first != slot) {
      _swap(first, slot);
    }
  }

  void _onTapUp(TapUpDetails d) {
    _keyboard = false;
    _focus.requestFocus();
    final slot = _slotAt(d.localPosition);
    if (slot != null) {
      _cursor = slot;
      _activate(slot);
    }
  }

  void _onDragStart(DragStartDetails d) {
    final slot = _slotAt(d.localPosition);
    if (!_active || slot == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _keyboard = false;
      _selected = null;
      _dragSlot = slot;
      _pointer = d.localPosition;
      _grab = d.localPosition - _slotOffset(slot) * _cell;
    });
  }

  void _onDragUpdate(DragUpdateDetails d) {
    if (_dragSlot == null) return;
    setState(() => _pointer = d.localPosition);
  }

  void _onDragEnd({required bool cancelled}) {
    final from = _dragSlot;
    if (from == null) return;
    final droppedAt = (_pointer - _grab) / _cell;
    final to = cancelled ? null : _slotAt(_pointer);
    setState(() {
      _dragSlot = null;
      _hovered = null;
    });
    if (to == null || to == from) {
      _startGlide({from: droppedAt}); // let go off the board or where it began: glide back, no move used
    } else {
      _swap(from, to, droppedAt: droppedAt);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || !_active) return KeyEventResult.ignored;
    final key = event.logicalKey;
    var row = _cursor ~/ _n;
    var col = _cursor % _n;
    if (key == LogicalKeyboardKey.arrowLeft) {
      col = math.max(0, col - 1);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      col = math.min(_n - 1, col + 1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      row = math.max(0, row - 1);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      row = math.min(_n - 1, row + 1);
    } else if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      _keyboard = true;
      _activate(_cursor);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.escape && _selected != null) {
      setState(() => _selected = null);
      return KeyEventResult.handled;
    } else {
      return KeyEventResult.ignored;
    }
    setState(() {
      _cursor = row * _n + col;
      _keyboard = true;
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _side = constraints.maxWidth;
          final dragged = _dragSlot;
          return Focus(
            focusNode: _focus,
            autofocus: true,
            onKeyEvent: _onKey,
            child: MouseRegion(
              cursor: !_active
                  ? MouseCursor.defer
                  : (dragged == null ? SystemMouseCursors.grab : SystemMouseCursors.grabbing),
              onHover: (e) {
                final slot = _slotAt(e.localPosition);
                if (_active && slot != _hovered) setState(() => _hovered = slot);
              },
              onExit: (_) => setState(() => _hovered = null),
              child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true, // each tile has its own label and action below
                gestures: {
                  TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                    TapGestureRecognizer.new,
                    (r) => r.onTapUp = _onTapUp,
                  ),
                  _TileDragRecognizer: GestureRecognizerFactoryWithHandlers<_TileDragRecognizer>(
                    _TileDragRecognizer.new,
                    (r) => r
                      ..dragStartBehavior = DragStartBehavior.down
                      ..onStart = _onDragStart
                      ..onUpdate = _onDragUpdate
                      ..onEnd = ((_) => _onDragEnd(cancelled: false))
                      ..onCancel = (() => _onDragEnd(cancelled: true)),
                  ),
                },
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: Size.square(_side),
                    painter: _BoardPainter(
                      glide: _glide,
                      reveal: _reveal,
                      glideFrom: _glideFrom,
                      image: widget.image,
                      n: _n,
                      tiles: widget.tiles,
                      selected: _selected,
                      hovered: _active && dragged == null ? _hovered : null,
                      dragSlot: dragged,
                      dragAt: dragged == null ? null : _pointer - _grab,
                      dropSlot: dragged == null ? null : _slotAt(_pointer),
                      cursor: _active && _keyboard ? _cursor : null,
                      highlight: scheme.primary,
                      hintFrom: widget.hintFrom,
                      hintTo: widget.hintTo,
                      onActivate: _active ? _activate : null,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A drag that starts after a few pixels, so tiles feel stuck to the finger. It also wins over a
/// scrolling page around the board.
class _TileDragRecognizer extends PanGestureRecognizer {
  _TileDragRecognizer() {
    gestureSettings = const DeviceGestureSettings(touchSlop: 4);
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter({
    required this.glide,
    required this.reveal,
    required this.glideFrom,
    required this.image,
    required this.n,
    required this.tiles,
    required this.selected,
    required this.hovered,
    required this.dragSlot,
    required this.dragAt,
    required this.dropSlot,
    required this.cursor,
    required this.highlight,
    required this.hintFrom,
    required this.hintTo,
    required this.onActivate,
  }) : super(repaint: Listenable.merge([glide, reveal]));

  final Animation<double> glide;
  final Animation<double> reveal;
  final Map<int, Offset> glideFrom;
  final ui.Image image;
  final int n;
  final List<int> tiles;
  final int? selected;
  final int? hovered;
  final int? dragSlot;
  final Offset? dragAt; // top left corner of the dragged tile, in pixels
  final int? dropSlot;
  final int? cursor;
  final Color highlight;
  final int? hintFrom;
  final int? hintTo;
  final void Function(int slot)? onActivate;

  final Paint _picture = Paint()..filterQuality = FilterQuality.medium;

  Offset _slotOffset(int slot) => Offset((slot % n).toDouble(), (slot ~/ n).toDouble());

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / n;
    final open = 1 - Curves.easeInOutCubic.transform(reveal.value);
    final whole = Offset.zero & size;

    // Centre-crop the source image to a square so pieces are not stretched.
    final side = math.min(image.width, image.height).toDouble();
    final corner = Offset((image.width - side) / 2, (image.height - side) / 2);

    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(whole, const Radius.circular(12)));
    if (open == 0) {
      canvas.drawImageRect(image, corner & Size.square(side), whole, _picture);
      canvas.restore();
      return;
    }
    canvas.restore();

    // Smaller gaps and corners on busier boards, so the picture stays the main thing.
    final gap = (cell * 0.02).clamp(1.0, 2.0) * open;
    final radius = Radius.circular((cell * 0.08).clamp(3.0, 10.0) * open);
    final pieceSize = side / n;

    RRect shape(Offset at, {double scale = 1}) => RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: at + Offset(cell / 2, cell / 2),
            width: (cell - gap * 2) * scale,
            height: (cell - gap * 2) * scale,
          ),
          radius,
        );

    void drawTile(int slot, Offset at, {double scale = 1, bool lifted = false}) {
      final piece = tiles[slot];
      final src = corner + Offset((piece % n) * pieceSize, (piece ~/ n) * pieceSize) & Size.square(pieceSize);
      final frame = shape(at, scale: scale);
      if (lifted) {
        canvas.drawRRect(
          frame.shift(Offset(0, cell * 0.05)),
          Paint()
            ..color = Colors.black.withValues(alpha: 0.4)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.07),
        );
      }
      canvas.save();
      canvas.clipRRect(frame);
      canvas.drawImageRect(image, src, frame.outerRect, _picture);
      canvas.restore();
    }

    final t = Curves.easeOutCubic.transform(glide.value);
    final moving = glide.isAnimating ? glideFrom : const <int, Offset>{};

    for (var slot = 0; slot < n * n; slot++) {
      final at = _slotOffset(slot) * cell;
      if (slot == dragSlot || moving.containsKey(slot)) {
        // Its place stays visible as an empty socket while the tile is in the air.
        canvas.drawRRect(shape(at), Paint()..color = highlight.withValues(alpha: 0.14));
      }
      if (slot != dragSlot && slot != selected && !moving.containsKey(slot)) drawTile(slot, at);
    }

    final hover = hovered;
    if (hover != null && hover != selected) {
      canvas.drawRRect(shape(_slotOffset(hover) * cell), Paint()..color = Colors.white.withValues(alpha: 0.16));
    }

    // The hint. Shape as well as colour, so it reads for colour-blind players:
    // the tile to move has a dashed outline; where it belongs has a solid outline and a centre dot.
    if (hintTo != null) {
      final at = _slotOffset(hintTo!) * cell;
      _outline(canvas, shape(at), cell, kMint);
      final centre = at + Offset(cell / 2, cell / 2);
      canvas.drawCircle(centre, cell * 0.11, Paint()..color = Colors.black.withValues(alpha: 0.45));
      canvas.drawCircle(centre, cell * 0.08, Paint()..color = kMint);
    }
    if (hintFrom != null && hintFrom != dragSlot) {
      _dashedOutline(canvas, shape(_slotOffset(hintFrom!) * cell), cell, kSun);
    }

    // Moving tiles go on top. The last one listed is the one being pushed out of the way, so draw it first.
    for (final slot in moving.keys.toList().reversed) {
      final at = Offset.lerp(moving[slot]!, _slotOffset(slot), t)! * cell;
      drawTile(slot, at, scale: 1 + 0.05 * math.sin(math.pi * t), lifted: true);
    }

    if (selected != null) {
      final at = _slotOffset(selected!) * cell;
      drawTile(selected!, at, scale: 1.03, lifted: true);
      _outline(canvas, shape(at, scale: 1.03), cell, highlight);
    }
    if (dropSlot != null && dropSlot != dragSlot) {
      final frame = shape(_slotOffset(dropSlot!) * cell);
      canvas.drawRRect(frame, Paint()..color = highlight.withValues(alpha: 0.28));
      _outline(canvas, frame, cell, highlight);
    }
    if (dragSlot != null && dragAt != null) drawTile(dragSlot!, dragAt!, scale: 1.06, lifted: true);
    if (cursor != null) _outline(canvas, shape(_slotOffset(cursor!) * cell), cell, kCoral);
  }

  double _stroke(double cell) => (cell * 0.045).clamp(2.5, 5.0).toDouble();

  /// A coloured ring over a white one, so it stands out on both dark and light pictures.
  void _outline(Canvas canvas, RRect frame, double cell, Color color) {
    final width = _stroke(cell);
    final ring = frame.deflate(width / 2);
    final paint = Paint()..style = PaintingStyle.stroke;
    canvas.drawRRect(
        ring.deflate(width * 0.5),
        paint
          ..color = Colors.white
          ..strokeWidth = width);
    canvas.drawRRect(
        ring,
        paint
          ..color = color
          ..strokeWidth = width);
  }

  void _dashedOutline(Canvas canvas, RRect frame, double cell, Color color) {
    final width = _stroke(cell) + 0.5;
    final path = Path()..addRRect(frame.deflate(width / 2));
    final paint = Paint()..style = PaintingStyle.stroke;
    canvas.drawPath(
        path,
        paint
          ..color = Colors.black.withValues(alpha: 0.6)
          ..strokeWidth = width);
    final dash = (cell * 0.12).clamp(5.0, 14.0);
    for (final metric in path.computeMetrics()) {
      final count = (metric.length / (dash * 1.7)).round();
      final step = metric.length / count;
      for (var i = 0; i < count; i++) {
        canvas.drawPath(
          metric.extractPath(i * step, i * step + step * 0.6),
          paint
            ..color = color
            ..strokeWidth = width,
        );
      }
    }
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
        final cell = size.width / n;
        return [
          for (var slot = 0; slot < n * n; slot++)
            CustomPainterSemantics(
              rect: _slotOffset(slot) * cell & Size.square(cell),
              properties: SemanticsProperties(
                label: 'Row ${slot ~/ n + 1}, column ${slot % n + 1}: piece ${tiles[slot] + 1}',
                button: true,
                selected: slot == selected,
                textDirection: TextDirection.ltr,
                onTap: onActivate == null ? null : () => onActivate!(slot),
              ),
            ),
        ];
      };

  @override
  bool shouldRebuildSemantics(_BoardPainter old) =>
      !listEquals(old.tiles, tiles) || old.selected != selected || (old.onActivate == null) != (onActivate == null);

  @override
  bool shouldRepaint(_BoardPainter old) =>
      !identical(old.tiles, tiles) ||
      !identical(old.glideFrom, glideFrom) ||
      !identical(old.image, image) ||
      old.n != n ||
      old.selected != selected ||
      old.hovered != hovered ||
      old.dragSlot != dragSlot ||
      old.dragAt != dragAt ||
      old.dropSlot != dropSlot ||
      old.cursor != cursor ||
      old.highlight != highlight ||
      old.hintFrom != hintFrom ||
      old.hintTo != hintTo;
}
