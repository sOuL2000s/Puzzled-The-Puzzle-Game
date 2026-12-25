import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// A short burst of confetti in the brand colours, played once when it is first shown.
/// Shows nothing when the device asks for reduced motion.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({super.key});

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
    ..forward();
  late final List<_Piece> _pieces = _throwPieces();

  static List<_Piece> _throwPieces() {
    final rng = math.Random();
    const colors = [kViolet, kCoral, kSun, kMint];
    return List.generate(140, (i) {
      final angle = -math.pi / 2 + (rng.nextDouble() - 0.5) * math.pi * 0.95;
      final speed = 0.4 + rng.nextDouble() * 0.75;
      return _Piece(
        velocity: Offset(math.cos(angle), math.sin(angle)) * speed,
        color: colors[i % colors.length],
        size: 6 + rng.nextDouble() * 6,
        spin: (rng.nextDouble() - 0.5) * 18,
        round: rng.nextInt(4) == 0,
      );
    });
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _ConfettiPainter(_time, _pieces)),
      ),
    );
  }
}

class _Piece {
  _Piece({
    required this.velocity,
    required this.color,
    required this.size,
    required this.spin,
    required this.round,
  });

  final Offset velocity; // in screen widths and heights a second
  final Color color;
  final double size;
  final double spin;
  final bool round;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.time, this.pieces) : super(repaint: time);

  final Animation<double> time;
  final List<_Piece> pieces;

  @override
  void paint(Canvas canvas, Size size) {
    if (time.value == 0 || time.value == 1) return;
    final t = time.value * 2.6;
    final reach = math.min(size.height, 900.0);
    final spread = math.min(size.width * 0.8, 900.0);
    final origin = Offset(size.width / 2, size.height * 0.55);
    final fade = (1 - (time.value - 0.7) / 0.3).clamp(0.0, 1.0).toDouble();
    for (final p in pieces) {
      final at = origin + Offset(p.velocity.dx * t * spread, (p.velocity.dy * t + 0.5 * t * t) * reach);
      if (at.dy > size.height + 20) continue;
      final paint = Paint()..color = p.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(p.spin * t);
      canvas.scale(1, math.cos(p.spin * t * 0.8).abs() * 0.8 + 0.2); // flutters as it falls
      if (p.round) {
        canvas.drawCircle(Offset.zero, p.size * 0.5, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.6),
            const Radius.circular(1.5),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}
