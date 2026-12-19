import 'package:flutter/material.dart';

import '../services/server_wake.dart';
import 'home_screen.dart';

/// Shown on launch until the API is awake and connected to its database.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  Duration _elapsed = Duration.zero;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
      ..repeat(reverse: true);
    _connect();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() {
      _failed = false;
      _elapsed = Duration.zero;
    });

    final ready = await ServerWaker.waitUntilReady(
      onTick: (elapsed) {
        if (mounted) setState(() => _elapsed = elapsed);
      },
    );
    if (!mounted) return;

    if (ready) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    } else {
      setState(() => _failed = true);
    }
  }

  String get _statusText {
    final s = _elapsed.inSeconds;
    if (s < 8) return 'Connecting to Puzzled…';
    if (s < 45) {
      return 'Waking up the server. Free hosting sleeps when idle, so this can take up to a minute.';
    }
    return 'Still starting. Thanks for your patience.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScaleTransition(
                  scale: Tween<double>(begin: 0.92, end: 1.08).animate(
                    CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
                  ),
                  child: Icon(Icons.extension, size: 96, color: theme.colorScheme.primary),
                ),
                const SizedBox(height: 24),
                Text(
                  'Puzzled',
                  style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 40),
                if (!_failed) ...[
                  const SizedBox(width: 220, child: LinearProgressIndicator()),
                  const SizedBox(height: 16),
                  Text(_statusText, textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  Text('${_elapsed.inSeconds}s', style: theme.textTheme.bodySmall),
                ] else ...[
                  const Text(
                    "Couldn't reach the server after a few minutes. Check your connection and try again.",
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _connect,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Try again'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
