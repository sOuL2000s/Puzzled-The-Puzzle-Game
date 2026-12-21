import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';

/// Soft gradient with floating colour blobs. Every screen sits on top of it.
class BrandBackground extends StatelessWidget {
  const BrandBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final top = dark ? const Color(0xFF1C1842) : const Color(0xFFEFEBFF);
    final bottom = dark ? const Color(0xFF0C0B20) : const Color(0xFFFFFFFF);
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [top, bottom],
              ),
            ),
          ),
        ),
        Positioned(top: -90, right: -70, child: _Blob(kCoral, dark ? 0.20 : 0.24, 280)),
        Positioned(bottom: -110, left: -90, child: _Blob(kMint, dark ? 0.16 : 0.20, 320)),
        Positioned(top: 140, left: -50, child: _Blob(kSun, dark ? 0.12 : 0.18, 170)),
        Positioned.fill(child: child),
      ],
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob(this.color, this.opacity, this.size);

  final Color color;
  final double opacity;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: opacity),
        ),
      ),
    );
  }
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
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? scheme.surface.withValues(alpha: dark ? 0.78 : 0.94) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.07),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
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
