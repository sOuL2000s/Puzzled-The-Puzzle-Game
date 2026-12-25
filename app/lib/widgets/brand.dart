import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';

/// Soft gradient with a glow of colour in the corners. Every screen sits on top of it.
/// Safe to nest: only the outermost one paints, so the glow never starts again part-way down a screen.
class BrandBackground extends StatelessWidget {
  const BrandBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.findAncestorWidgetOfExactType<BrandBackground>() != null) return child;

    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(child: CustomPaint(painter: _BackdropPainter(dark: dark))),
        ),
        Positioned.fill(child: child),
      ],
    );
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark ? const [Color(0xFF1C1842), Color(0xFF0C0B20)] : const [Color(0xFFEDE9FF), Color(0xFFFBFAFF)],
        ).createShader(rect),
    );

    // The glows grow with the window, so they look the same on a phone and on a wide monitor.
    final reach = (size.shortestSide * 0.85).clamp(280.0, 760.0).toDouble();
    void glow(Offset centre, Color color, double strength) {
      canvas.drawCircle(
        centre,
        reach,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: strength), color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: centre, radius: reach)),
      );
    }

    canvas.save();
    canvas.clipRect(rect);
    glow(Offset(size.width, 0), kCoral, dark ? 0.22 : 0.26);
    glow(Offset(0, size.height), kMint, dark ? 0.16 : 0.18);
    glow(Offset(size.width * 0.35, 0), kSun, dark ? 0.05 : 0.10);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.dark != dark;
}

/// The app icon, with a soft glow underneath.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 96, this.glow = true});

  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.23);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: glow
            ? [
                BoxShadow(
                  color: kViolet.withValues(alpha: 0.45),
                  blurRadius: size * 0.35,
                  offset: Offset(0, size * 0.12),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Image.asset('assets/icon/app_icon.png', width: size, height: size, fit: BoxFit.cover),
      ),
    );
  }
}

/// A rounded card that looks good on both light and dark themes.
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.gradient,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final LinearGradient? gradient;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: gradient == null ? scheme.surface.withValues(alpha: dark ? 0.78 : 0.94) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: gradient == null ? 0.6 : 0.0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.07),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      // The Material lets buttons and rows inside the card show their tap ripple.
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// One figure in a [StatStrip].
class StatItem {
  const StatItem({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;
}

/// Figures side by side in equal columns. Long numbers shrink to fit and never wrap, so the
/// strip keeps one height on the narrowest phones.
class StatStrip extends StatelessWidget {
  const StatStrip({super.key, required this.items, this.onGradient = false});

  final List<StatItem> items;

  /// White text, for use on top of [kBrandGradient].
  final bool onGradient;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final strong = onGradient ? Colors.white : scheme.onSurface;
    final soft = onGradient ? Colors.white.withValues(alpha: 0.85) : scheme.onSurfaceVariant;
    final accent = onGradient ? kSun : scheme.primary;
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) Container(width: 1, height: 32, color: soft.withValues(alpha: 0.25)),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        Icon(items[i].icon, size: 18, color: accent),
                        const SizedBox(width: 5),
                        Text(
                          items[i].value,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: strong,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(items[i].label, style: TextStyle(fontSize: 12, color: soft)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A message with a button to try again, for when something could not be loaded.
class RetryMessage extends StatelessWidget {
  const RetryMessage({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 48, color: theme.colorScheme.primary),
            const SizedBox(height: 14),
            Text(message, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 18),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cycles through playful lines with a little slide-and-fade.
class WittyLine extends StatefulWidget {
  const WittyLine({
    super.key,
    required this.lines,
    this.style,
    this.interval = const Duration(milliseconds: 2800),
    this.align = TextAlign.center,
  });

  final List<String> lines;
  final TextStyle? style;
  final Duration interval;
  final TextAlign align;

  @override
  State<WittyLine> createState() => _WittyLineState();
}

class _WittyLineState extends State<WittyLine> {
  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.lines.length > 1) {
      _timer = Timer.periodic(widget.interval, (_) {
        if (mounted) setState(() => _index = (_index + 1) % widget.lines.length);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.35), end: Offset.zero).animate(anim),
          child: child,
        ),
      ),
      child: Text(
        widget.lines[_index],
        key: ValueKey<int>(_index),
        textAlign: widget.align,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: widget.style,
      ),
    );
  }
}

/// A Scaffold drawn on top of [BrandBackground], so the AppBar shows the brand
/// gradient instead of a white strip.
class BrandScaffold extends StatelessWidget {
  const BrandScaffold({super.key, this.appBar, required this.body});

  final PreferredSizeWidget? appBar;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return BrandBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: appBar,
        body: body,
      ),
    );
  }
}
